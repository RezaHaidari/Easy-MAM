// End-to-end tests on synthetic fixtures produced by tools/testdata/make_fixtures.py:
//   colors.mp4          30 s: red (0-10 s), green (10-20 s), blue (20-30 s), hard cuts
//   models/fake-clip    tiny CLIP-like ONNX pair + CLIP BPE tokenizer.json + golden.json
//   models/fake-transnet  TransNetV2-shaped ONNX that flags frame differences
//   spm/                tiny SentencePiece model + golden token ids

#include <doctest/doctest.h>

#include <atomic>
#include <condition_variable>
#include <mutex>
#include <optional>

#include "common/fs.h"
#include "config/model_spec.h"
#include "emai/emai.h"
#include "embed/onnx_external.h"
#include "engine/engine.h"
#include "temporal/segments.h"
#if EMAI_WITH_SENTENCEPIECE
#include "tokenize/sentencepiece_tokenizer.h"
#endif

using namespace emai;

namespace {

const fs::path kFixtures = EMAI_FIXTURES_DIR;

bool fixtures_available() {
    if (fs::exists(kFixtures / "colors.mp4") && fs::exists(kFixtures / "models" / "fake-clip" / "model.json")) return true;
    WARN_MESSAGE(false, ("fixtures missing: run tools/testdata/make_fixtures.py --out " + path_to_utf8(kFixtures)));
    return false;
}

std::string video() { return path_to_utf8(kFixtures / "colors.mp4"); }

Json base_config(const std::string& cache_name) {
    const fs::path cache = fs::temp_directory_path() / cache_name;
    fs::remove_all(cache);
    return Json{{"cache_dir", path_to_utf8(cache)},
                {"resources_dir", path_to_utf8(fs::path(EMAI_REPO_DIR) / "config")},
                {"log_level", "warn"},
                {"models", {{"frame_encoder", path_to_utf8(kFixtures / "models" / "fake-clip")}}}};
}

Json run(Engine& engine, bool query, const Json& request, std::vector<Json>* all = nullptr) {
    std::mutex m;
    std::condition_variable cv;
    std::optional<Json> terminal;
    auto sink = [&](const Json& e) {
        std::lock_guard lock(m);
        if (all) all->push_back(e);
        const std::string t = e.value("type", "");
        if (t == "done" || t == "error" || t == "cancelled") {
            terminal = e;
            cv.notify_all();
        }
    };
    if (query) engine.start_query(request, sink);
    else engine.start_index(request, sink);
    std::unique_lock lock(m);
    cv.wait(lock, [&] { return terminal.has_value(); });
    return *terminal;
}

// Scripted verifier: accepts "red" but only for 2-8 s, rejects everything else.
class ScriptedVerifier final : public IVerifier {
public:
    std::string id() const override { return "scripted"; }
    VerifyResult verify(const VerifyRequest& r, const CancelToken&) override {
        CHECK(!r.frames.empty());
        for (const auto& f : r.frames) {
            CHECK(f.time_sec >= r.start_sec - 0.1);
            CHECK(f.time_sec <= r.end_sec + 0.1);
            CHECK(!f.image.empty());
        }
        VerifyResult out;
        if (r.query == "red") {
            out.verdict = Verdict::Partial;
            out.start_sec = 2.0;
            out.end_sec = 8.0;
            out.confidence = 0.9f;
            out.caption = "A red screen.";
        } else {
            out.verdict = Verdict::No;
            out.confidence = 0.8f;
        }
        return out;
    }
};

}  // namespace

TEST_SUITE("integration") {
    TEST_CASE("probe reads video metadata") {
        if (!fixtures_available()) return;
        Engine engine(EngineConfig::from_json(base_config("emai-it-probe")));
        const VideoInfo info = engine.probe(path_from_utf8(video()));
        CHECK(info.duration_sec == doctest::Approx(30.0).epsilon(0.02));
        CHECK(info.width == 320);
        CHECK(info.height == 240);
        CHECK(info.fps == doctest::Approx(25.0));
    }

    TEST_CASE("index then query finds each colour segment") {
        if (!fixtures_available()) return;
        Engine engine(EngineConfig::from_json(base_config("emai-it-query")));
        std::vector<Json> events;
        const Json idx = run(engine, false, Json{{"video", video()}}, &events);
        REQUIRE_MESSAGE(idx["type"] == "done", idx.dump());
        CHECK(idx["result"]["cached"] == false);
        CHECK(idx["result"]["frames"].get<int>() == doctest::Approx(30).epsilon(0.1));
        CHECK(idx["result"]["shots"] == 2);
        CHECK(idx["result"]["thumbnails"].size() > 5);
        CHECK(std::any_of(events.begin(), events.end(), [](const Json& e) { return e["type"] == "progress"; }));

        const std::vector<std::pair<std::string, std::pair<double, double>>> expected{
            {"red", {0, 10}}, {"green", {10, 20}}, {"blue", {20, 30}}};
        for (const auto& [query, span] : expected) {
            std::vector<Json> qevents;
            const Json q = run(engine, true, Json{{"video", video()}, {"query", query}, {"verify", false}}, &qevents);
            REQUIRE_MESSAGE(q["type"] == "done", q.dump());
            const Json segs = q["result"]["segments"];
            REQUIRE_MESSAGE(segs.size() == 1, (query + ": " + segs.dump()));
            const double iou = temporal_iou(segs[0]["start"], segs[0]["end"], span.first, span.second);
            CHECK_MESSAGE(iou > 0.95, (query + ": " + segs.dump()));
            CHECK(segs[0]["status"] == "candidate");
            CHECK(segs[0]["confidence"].get<double>() > 0.9);
            CHECK(std::any_of(qevents.begin(), qevents.end(), [](const Json& e) { return e["type"] == "scores"; }));
        }

        // Nothing matches a concept that is not in the video.
        const Json none = run(engine, true, Json{{"video", video()}, {"query", "yellow"}, {"verify", false}});
        REQUIRE(none["type"] == "done");
        CHECK(none["result"]["segments"].empty());

        // Re-indexing is served from the cache.
        const Json again = run(engine, false, Json{{"video", video()}});
        CHECK(again["result"]["cached"] == true);
    }

    TEST_CASE("verification refines, rejects and streams segments") {
        if (!fixtures_available()) return;
        auto registry = BackendRegistry::with_builtins();
        registry.add_verifier("scripted", "test", [](const ModelSpec&, const RuntimeOptions&) {
            return std::make_shared<ScriptedVerifier>();
        });
        Json cfg = base_config("emai-it-verify");
        cfg["models"]["verifier"] = Json{{"backend", "scripted"}};
        Engine engine(EngineConfig::from_json(cfg), std::move(registry));
        REQUIRE(run(engine, false, Json{{"video", video()}})["type"] == "done");

        std::vector<Json> events;
        const Json red = run(engine, true, Json{{"video", video()}, {"query", "red"}}, &events);
        REQUIRE_MESSAGE(red["type"] == "done", red.dump());
        const Json seg = red["result"]["segments"][0];
        CHECK(seg["status"] == "verified");
        CHECK(seg["refined"] == true);
        CHECK(seg["start"].get<double>() == doctest::Approx(2.0));
        CHECK(seg["end"].get<double>() == doctest::Approx(8.0));
        CHECK(seg["caption"] == "A red screen.");
        CHECK(red["result"]["verified"] == true);
        CHECK(std::any_of(events.begin(), events.end(), [](const Json& e) { return e["type"] == "segment"; }));
        CHECK(std::any_of(events.begin(), events.end(),
                          [](const Json& e) { return e["type"] == "segments" && e["phase"] == "candidates"; }));

        const Json blue = run(engine, true, Json{{"video", video()}, {"query", "blue"}});
        CHECK(blue["result"]["segments"][0]["status"] == "rejected");
        CHECK(blue["result"]["stats"]["rejected"] == 1);
    }

    TEST_CASE("frame grabs on 60 fps video land at or just after each target") {
        const fs::path clip = kFixtures / "motion60.mp4";
        if (!fs::exists(clip)) return;
        auto source = BackendRegistry::with_builtins().create_frame_source(IndexingOptions{});
        const VideoInfo info = source->open(clip);
        CHECK(info.fps == doctest::Approx(60.0));
        CancelToken never;
        // Forward, backward and far jumps (re-seeks into a 4 s GOP with B-frames).
        const std::vector<double> targets{0.5, 0.52, 3.9, 1.25, 5.8, 2.0};
        for (double t : targets) {
            const auto frames = source->grab({t}, 128, never);
            REQUIRE(frames.size() == 1);
            CHECK(frames[0].time_sec >= t - 1e-3);
            CHECK(frames[0].time_sec <= t + 0.1);  // non-reference frames may be skipped
            CHECK(frames[0].image.width == 128);
        }
        // Several targets in one call keep decoding forward.
        const auto batch = source->grab({1.0, 1.5, 2.0, 2.5}, 64, never);
        REQUIRE(batch.size() == 4);
        for (size_t i = 1; i < batch.size(); ++i) CHECK(batch[i].time_sec > batch[i - 1].time_sec);
        // A full decode pass afterwards still sees every sampled frame.
        size_t count = 0;
        source->decode({StreamSpec{2.0, 64}}, [&](Frame&&) { ++count; }, nullptr, never);
        CHECK(count == 12);
    }

    TEST_CASE("TransNetV2 backend detects the cuts") {
        if (!fixtures_available()) return;
        Json cfg = base_config("emai-it-transnet");
        cfg["models"]["shot_detector"] = path_to_utf8(kFixtures / "models" / "fake-transnet");
        Engine engine(EngineConfig::from_json(cfg));
        const Json idx = run(engine, false, Json{{"video", video()}});
        REQUIRE_MESSAGE(idx["type"] == "done", idx.dump());
        CHECK(idx["result"]["shots"] == 2);
    }

    TEST_CASE("model validation checks golden parity") {
        if (!fixtures_available()) return;
        Engine engine(EngineConfig::from_json(base_config("emai-it-validate")));
        const Json report = engine.validate_model(kFixtures / "models" / "fake-clip");
        CHECK_MESSAGE(report["ok"] == true, report.dump(2));
        CHECK(report["checks"].size() >= 4);
        const Json bad = engine.validate_model(kFixtures / "does-not-exist");
        CHECK(bad["ok"] == false);
    }

    TEST_CASE("weights moved to a memory-mapped file give identical results") {
        if (!fixtures_available()) return;
        const fs::path dir = fs::temp_directory_path() / "emai-it-external";
        std::error_code ec;
        fs::remove_all(dir, ec);
        fs::copy(kFixtures / "models" / "fake-clip", dir, fs::copy_options::recursive);
        std::string why;
        // The fixture's tensors are tiny: move everything of 16 bytes or more.
        REQUIRE_MESSAGE(externalize_onnx_weights(dir / "image_encoder.onnx", 16, &why), why);
        REQUIRE_MESSAGE(externalize_onnx_weights(dir / "text_encoder.onnx", 16, &why), why);
        CHECK(fs::exists(dir / "text_encoder.onnx.weights"));
        CHECK(onnx_uses_external_data(dir / "text_encoder.onnx"));
        CHECK_FALSE(externalize_onnx_weights(dir / "text_encoder.onnx", 16, &why));  // done once
        CHECK(fs::file_size(dir / "text_encoder.onnx") < fs::file_size(kFixtures / "models" / "fake-clip" / "text_encoder.onnx"));
        Engine engine(EngineConfig::from_json(base_config("emai-it-external-cache")));
        const Json report = engine.validate_model(dir);  // golden embeddings still match
        CHECK_MESSAGE(report["ok"] == true, report.dump(2));
        fs::remove_all(dir, ec);
    }

    TEST_CASE("cancellation ends a job with a cancelled event") {
        if (!fixtures_available()) return;
        Engine engine(EngineConfig::from_json(base_config("emai-it-cancel")));
        std::mutex m;
        std::condition_variable cv;
        std::optional<Json> terminal;
        std::atomic<JobId> id{0};  // written here, read by the engine thread
        id = engine.start_index(Json{{"video", video()}, {"force", true}}, [&](const Json& e) {
            if (e["type"] == "progress") engine.cancel(id.load());
            const std::string t = e.value("type", "");
            if (t == "done" || t == "error" || t == "cancelled") {
                std::lock_guard lock(m);
                terminal = e;
                cv.notify_all();
            }
        });
        std::unique_lock lock(m);
        cv.wait(lock, [&] { return terminal.has_value(); });
        CHECK((*terminal)["type"] == "cancelled");
    }

    TEST_CASE("C API runs a full index job") {
        if (!fixtures_available()) return;
        char* err = nullptr;
        emai_engine* engine = emai_engine_create(base_config("emai-it-capi").dump().c_str(), &err);
        REQUIRE(engine != nullptr);
        struct State {
            std::mutex m;
            std::condition_variable cv;
            std::vector<std::string> types;
            bool finished = false;
        } state;
        auto cb = [](emai_job_id, char* json, void* user) {
            auto* s = static_cast<State*>(user);
            const Json e = Json::parse(json);
            emai_string_free(json);
            std::lock_guard lock(s->m);
            s->types.push_back(e["type"]);
            if (e["type"] == "done" || e["type"] == "error") {
                s->finished = true;
                s->cv.notify_all();
            }
        };
        const std::string req = Json{{"video", video()}}.dump();
        CHECK(emai_index_video(engine, req.c_str(), cb, &state) > 0);
        {
            std::unique_lock lock(state.m);
            state.cv.wait(lock, [&] { return state.finished; });
        }
        CHECK(state.types.back() == "done");
        emai_engine_destroy(engine);
    }

#if EMAI_WITH_SENTENCEPIECE
    TEST_CASE("SentencePiece tokenizer matches the Python reference") {
        const fs::path dir = kFixtures / "spm";
        if (!fs::exists(dir / "golden.json")) {
            WARN_MESSAGE(false, "SentencePiece fixture missing");
            return;
        }
        ModelSpec spec;
        spec.id = "spm";
        spec.dir = dir;
        const Json golden = parse_json(read_text_file(dir / "golden.json"), "golden");
        const SentencePieceTokenizer tok(Json{{"file", "tokenizer.model"}, {"add_bos", false}, {"add_eos", true}}, spec);
        for (const Json& c : golden["cases"]) {
            std::vector<int64_t> expected = c["ids"].get<std::vector<int64_t>>();
            expected.push_back(golden["eos_id"].get<int64_t>());
            CHECK(tok.encode(c["text"].get<std::string>(), 64) == expected);
        }
    }
#endif
}
