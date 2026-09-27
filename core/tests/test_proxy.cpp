// Proxy files: built while indexing, reused, rebuilt when settings change, and
// decoded by the AI stages instead of the original.

#include <doctest/doctest.h>

#include <condition_variable>
#include <mutex>
#include <optional>

#include "common/fs.h"
#include "decode/proxy.h"
#include "engine/engine.h"

using namespace emai;

namespace {

const fs::path kFixtures = EMAI_FIXTURES_DIR;

struct ProxyHarness {
    fs::path cache;
    std::unique_ptr<Engine> engine;

    ProxyHarness(const std::string& name, Json proxy = Json::object()) {
        cache = fs::temp_directory_path() / name;
        fs::remove_all(cache);
        engine = std::make_unique<Engine>(EngineConfig::from_json(config(proxy)));
    }

    Json config(const Json& proxy) const {
        return Json{{"cache_dir", path_to_utf8(cache)},
                    {"resources_dir", path_to_utf8(fs::path(EMAI_REPO_DIR) / "config")},
                    {"log_level", "warn"},
                    {"models", {{"frame_encoder", path_to_utf8(kFixtures / "models" / "fake-clip")}}},
                    {"pipeline", {{"indexing", {{"proxy", proxy}}}}}};
    }

    Json index(const Json& request, std::vector<Json>* events = nullptr) {
        std::mutex m;
        std::condition_variable cv;
        std::optional<Json> terminal;
        engine->start_index(request, [&](const Json& e) {
            std::lock_guard lock(m);
            if (events) events->push_back(e);
            const std::string t = e.value("type", "");
            if (t == "done" || t == "error" || t == "cancelled") {
                terminal = e;
                cv.notify_all();
            }
        });
        std::unique_lock lock(m);
        cv.wait(lock, [&] { return terminal.has_value(); });
        return *terminal;
    }
};

std::string clip() { return path_to_utf8(kFixtures / "motion60.mp4"); }

}  // namespace

TEST_CASE("a proxy is only worth building for heavy sources") {
    ProxyOptions o;  // 480p, 30 fps
    VideoInfo v;
    v.width = 3840, v.height = 2160, v.fps = 60, v.video_codec = "hevc";
    CHECK(proxy_worthwhile(v, o));
    v.width = 854, v.height = 480, v.fps = 30, v.video_codec = "h264";
    CHECK_FALSE(proxy_worthwhile(v, o));
    v.fps = 60;
    CHECK(proxy_worthwhile(v, o));  // frame rate alone
    v.fps = 25, v.video_codec = "prores";
    CHECK(proxy_worthwhile(v, o));  // slow codec alone
    ProxyOptions tall = o;
    tall.height = 720;
    CHECK(proxy_signature(tall) != proxy_signature(o));
    CHECK_FALSE(available_proxy_encoders().empty());
}

TEST_SUITE("integration") {
    TEST_CASE("indexing builds, reuses and rebuilds the proxy, and decodes from it") {
        if (!fs::exists(kFixtures / "motion60.mp4")) return;
        ProxyHarness h("emai-it-proxy");
        std::vector<Json> events;
        const Json first = h.index(Json{{"video", clip()}}, &events);
        REQUIRE_MESSAGE(first["type"] == "done", first.dump());
        const Json& r = first["result"];
        CHECK(r["proxy_status"] == "built");
        CHECK(r["decoded_from"] == "proxy");
        CHECK(std::any_of(events.begin(), events.end(), [](const Json& e) { return e.value("stage", "") == "proxy"; }));
        const Json proxy = r["proxy"];
        REQUIRE(proxy.is_object());
        CHECK(proxy["fps"].get<double>() == doctest::Approx(30.0));
        CHECK(proxy["height"] == 180);  // never upscaled
        CHECK(proxy["has_audio"] == true);
        CHECK(proxy["bytes"].get<int64_t>() > 0);
        CHECK(r["info"]["fps"].get<double>() == doctest::Approx(60.0));  // the record describes the original
        CHECK(r["frames"].get<int>() == doctest::Approx(6).epsilon(0.2));

        // The proxy is a regular, fast-seeking MP4 with the original's timeline.
        auto source = BackendRegistry::with_builtins().create_frame_source(IndexingOptions{});
        const VideoInfo pi = source->open(path_from_utf8(proxy["path"].get<std::string>()));
        CHECK(pi.video_codec == "h264");
        CHECK(pi.duration_sec == doctest::Approx(6.0).epsilon(0.05));
        CHECK(pi.has_audio);
        CancelToken never;
        for (double t : {0.4, 2.71, 5.5, 1.0}) {
            const auto f = source->grab({t}, 64, never);
            REQUIRE(f.size() == 1);
            CHECK(f[0].time_sec >= t - 1e-3);
            CHECK(f[0].time_sec <= t + 1.0 / 30 + 1e-3);
        }
        CHECK(source->decode_audio(16000, nullptr, never).size() == doctest::Approx(6 * 16000).epsilon(0.05));

        // Unchanged settings: reused. Re-index still decodes from the proxy.
        const Json again = h.index(Json{{"video", clip()}, {"force", true}});
        CHECK(again["result"]["proxy_status"] == "cached");
        CHECK(again["result"]["decoded_from"] == "proxy");

        // Explicit rebuild.
        CHECK(h.index(Json{{"video", clip()}, {"rebuild_proxy", true}})["result"]["proxy_status"] == "built");

        // New settings: rebuilt at the new size.
        h.engine->reconfigure(EngineConfig::from_json(h.config(Json{{"height", 144}, {"audio", false}})));
        const Json small = h.index(Json{{"video", clip()}});
        CHECK(small["result"]["proxy_status"] == "built");
        CHECK(small["result"]["proxy"]["height"] == 144);
        CHECK(small["result"]["proxy"]["has_audio"] == false);

        // Proxies not used for analysis: the original is decoded.
        h.engine->reconfigure(EngineConfig::from_json(h.config(Json{{"height", 144}, {"audio", false}, {"use_for_analysis", false}})));
        CHECK(h.index(Json{{"video", clip()}, {"force", true}})["result"]["decoded_from"] == "original");

        // Disabled: nothing is built or decoded from it.
        h.engine->reconfigure(EngineConfig::from_json(h.config(Json{{"enabled", false}})));
        const Json off = h.index(Json{{"video", clip()}, {"force", true}});
        CHECK(off["result"]["proxy_status"] == "disabled");
        CHECK(off["result"]["decoded_from"] == "original");
    }

    TEST_CASE("light sources get no proxy, and a cancelled build leaves no file") {
        if (!fs::exists(kFixtures / "motion60.mp4")) return;
        ProxyHarness h("emai-it-proxy-light");
        const Json light = h.index(Json{{"video", path_to_utf8(kFixtures / "colors.mp4")}});  // 320x240 H.264 @ 25
        CHECK(light["result"]["proxy_status"] == "not_needed");
        CHECK(light["result"]["proxy"].is_null());

        CancelToken cancel;
        cancel.cancel();
        const fs::path out = h.cache / "cancelled" / "proxy.mp4";
        CHECK_THROWS_AS(build_proxy(kFixtures / "motion60.mp4", out, ProxyOptions{}, "none", nullptr, cancel), Cancelled);
        CHECK_FALSE(fs::exists(out));
        CHECK(fs::is_empty(out.parent_path()));
    }
}
