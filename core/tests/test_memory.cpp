// Model residency (ready -> light -> unloaded), the memory budget, trim and the data cache.

#include <doctest/doctest.h>

#include <condition_variable>
#include <fstream>
#include <mutex>
#include <optional>
#include <thread>

#include "common/fs.h"
#include "common/memory.h"
#include "describe/scene_describer.h"
#include "engine/engine.h"
#include "index/data_cache.h"

using namespace emai;

namespace {

const fs::path kFixtures = EMAI_FIXTURES_DIR;

bool fixtures_available() {
    return fs::exists(kFixtures / "colors.mp4") && fs::exists(kFixtures / "models" / "fake-clip" / "model.json");
}

std::string video() { return path_to_utf8(kFixtures / "colors.mp4"); }

struct Counters {
    std::atomic<int> vlm_loads{0}, vlm_released{0}, vlm_destroyed{0}, asr_loads{0}, asr_destroyed{0};
};

class CountingVlm final : public IVerifier, public ISceneDescriber {
public:
    explicit CountingVlm(Counters& c) : c_(c) { ++c_.vlm_loads; }
    ~CountingVlm() override { ++c_.vlm_destroyed; }
    std::string id() const override { return "counting-vlm"; }
    VerifyResult verify(const VerifyRequest&, const CancelToken&) override { return {}; }
    ISceneDescriber* describer() override { return this; }
    SceneDescription describe(const DescribeRequest& r, const CancelToken&) override {
        buffers_ = true;
        SceneDescription d;
        d.summary = "window at " + std::to_string(static_cast<int>(r.start_sec));
        return d;
    }
    bool release_buffers() override {
        if (!buffers_) return false;
        buffers_ = false;
        ++c_.vlm_released;
        return true;
    }

private:
    Counters& c_;
    bool buffers_ = false;
};

class CountingAsr final : public ITranscriber {
public:
    explicit CountingAsr(Counters& c) : c_(c) { ++c_.asr_loads; }
    ~CountingAsr() override { ++c_.asr_destroyed; }
    std::string id() const override { return "counting-asr"; }
    std::vector<TranscriptSegment> transcribe(const std::vector<float>&, const std::string&,
                                              const std::function<void(double)>&, const CancelToken&) override {
        return {{0.5, 2.0, "hello"}};
    }

private:
    Counters& c_;
};

// A model folder whose files make it `mb` megabytes, so the budget logic sees a real size.
std::string model_folder(const fs::path& root, const std::string& id, const std::string& role, int mb) {
    const fs::path dir = root / id;
    fs::create_directories(dir);
    write_file_atomic(dir / "model.json",
                      Json{{"id", id}, {"role", role}, {"backend", "counting"}, {"params", Json::object()}}.dump());
    std::ofstream(dir / "weights.bin", std::ios::binary) << std::string(static_cast<size_t>(mb) << 20, '\0');
    return path_to_utf8(dir);
}

struct Harness {
    Counters counters;
    fs::path root;
    std::unique_ptr<Engine> engine;

    Harness(const std::string& name, Json memory) {
        // Automatic settings depend on the machine; tests choose them explicitly.
        if (!memory.contains("exclusive_models")) memory["exclusive_models"] = false;
        if (!memory.contains("near_lossless")) memory["near_lossless"] = false;
        // The fixture models are a few MB: count them all as large for the exclusive rule.
        if (!memory.contains("small_model_mb")) memory["small_model_mb"] = 0;
        root = fs::temp_directory_path() / name;
        fs::remove_all(root);
        fs::create_directories(root);
        BackendRegistry registry = BackendRegistry::with_builtins();
        registry.add_verifier("counting", "test", [this](const ModelSpec&, const RuntimeOptions&) {
            return std::make_shared<CountingVlm>(counters);
        });
        registry.add_transcriber("counting", "test", [this](const ModelSpec&, const RuntimeOptions&) {
            return std::make_shared<CountingAsr>(counters);
        });
        const Json config{{"cache_dir", path_to_utf8(root / "cache")},
                          {"resources_dir", path_to_utf8(fs::path(EMAI_REPO_DIR) / "config")},
                          {"log_level", "warn"},
                          {"runtime", {{"memory", memory}}},
                          {"models",
                           {{"frame_encoder", path_to_utf8(kFixtures / "models" / "fake-clip")},
                            {"verifier", model_folder(root, "vlm", "verifier", 3)},
                            {"transcriber", model_folder(root, "asr", "transcriber", 2)}}}};
        engine = std::make_unique<Engine>(EngineConfig::from_json(config), std::move(registry));
    }

    Json run(const std::string& kind, const Json& request) {
        std::mutex m;
        std::condition_variable cv;
        std::optional<Json> terminal;
        auto sink = [&](const Json& e) {
            const std::string t = e.value("type", "");
            if (t == "done" || t == "error" || t == "cancelled") {
                std::lock_guard lock(m);
                terminal = e;
                cv.notify_all();
            }
        };
        if (kind == "index") engine->start_index(request, sink);
        else engine->start_analyze(request, sink);
        std::unique_lock lock(m);
        cv.wait(lock, [&] { return terminal.has_value(); });
        return *terminal;
    }

    Json model(const std::string& role) {
        const Json info = engine->memory_info();
        for (const Json& m : info["models"]) {
            if (m["role"] == role) return m;
        }
        return Json();
    }
};

}  // namespace

TEST_CASE("process memory statistics are available") {
    CHECK(process_resident_bytes() > 0);
    CHECK(physical_memory_bytes() > process_resident_bytes());
    release_free_heap();  // must be harmless at any time
}

TEST_CASE("data cache reuses indexes and notices changes on disk") {
    if (!fixtures_available()) return;
    Harness h("emai-mem-cache", Json::object());
    REQUIRE(h.run("index", Json{{"video", video()}})["type"] == "done");
    const std::string fp = fs::directory_iterator(h.root / "cache")->path().filename().string();
    const VideoStore store(h.root / "cache", fp);
    DataCache cache(64ll << 20);
    const auto a = cache.embeddings(store, "fake-clip");
    const auto b = cache.embeddings(store, "fake-clip");
    CHECK(a.get() == b.get());
    CHECK(cache.stats().indexes == 1);
    CHECK(cache.stats().index_bytes > 0);

    // Rewriting the index (as a re-index does) invalidates the entry.
    store.save_embeddings(*a);
    fs::last_write_time(store.embeddings_file("fake-clip"), fs::file_time_type::clock::now() + std::chrono::seconds(2));
    const auto c = cache.embeddings(store, "fake-clip");
    CHECK(c.get() != a.get());

    CHECK(cache.analysis(store) == nullptr);  // not analyzed yet
    cache.set_index_budget(1);                // smaller than any index: nothing is kept
    CHECK(cache.stats().indexes == 0);
    CHECK(cache.embeddings(store, "fake-clip") != nullptr);
    CHECK(cache.stats().indexes == 0);
}

TEST_SUITE("integration") {
    TEST_CASE("idle models go light, then unload; trim does it on demand") {
        if (!fixtures_available()) return;
        Harness h("emai-mem-trim", Json{{"keep_warm_sec", 0}, {"context_idle_sec", 3600}});
        REQUIRE(h.run("index", Json{{"video", video()}})["type"] == "done");
        REQUIRE(h.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}})["type"] == "done");

        // Ready: loaded once, kept for the next job.
        CHECK(h.model("verifier")["state"] == "ready");
        REQUIRE(h.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}})["type"] == "done");
        CHECK(h.counters.vlm_loads == 1);

        // Light: working buffers released, weights kept, next job re-uses the model.
        const Json t1 = h.engine->trim(1);
        CHECK(t1["rss_after"].get<int64_t>() > 0);
        CHECK(h.counters.vlm_released == 1);
        CHECK(h.model("verifier")["state"] == "light");
        REQUIRE(h.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}})["type"] == "done");
        CHECK(h.counters.vlm_loads == 1);
        CHECK(h.model("verifier")["state"] == "ready");

        // Unloaded: every idle model is freed and loads again when needed.
        const Json t2 = h.engine->trim(2);
        CHECK(t2["released"].size() >= 2);  // encoder + verifier
        CHECK(h.counters.vlm_destroyed == 1);
        CHECK(h.engine->memory_info()["models"].empty());
        REQUIRE(h.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}})["type"] == "done");
        CHECK(h.counters.vlm_loads == 2);
        CHECK(h.engine->memory_info()["cache"]["analyses"].get<int>() >= 0);
    }

    TEST_CASE("the idle timer releases buffers and unloads models by itself") {
        if (!fixtures_available()) return;
        Harness h("emai-mem-timer", Json{{"keep_warm_sec", 6}, {"context_idle_sec", 0}});
        REQUIRE(h.run("index", Json{{"video", video()}})["type"] == "done");
        REQUIRE(h.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}})["type"] == "done");
        // context_idle_sec = 0: the next sweep (every 5 s) releases the buffers ...
        for (int i = 0; i < 80 && h.counters.vlm_released == 0; ++i) std::this_thread::sleep_for(std::chrono::milliseconds(100));
        CHECK(h.counters.vlm_released == 1);
        // ... and keep_warm_sec = 6 unloads the model a sweep later.
        for (int i = 0; i < 80 && h.counters.vlm_destroyed == 0; ++i) std::this_thread::sleep_for(std::chrono::milliseconds(100));
        CHECK(h.counters.vlm_destroyed == 1);
    }

    TEST_CASE("exclusive mode unloads idle models first; a cached index needs no encoder") {
        if (!fixtures_available()) return;
        Harness h("emai-mem-exclusive", Json{{"exclusive_models", true}, {"keep_warm_sec", 0}});
        REQUIRE(h.run("index", Json{{"video", video()}})["type"] == "done");
        CHECK(h.model("frame_encoder")["state"] == "ready");
        const Json done = h.run("analyze", Json{{"video", video()}, {"stages", {"tags", "speech", "scenes"}}});
        REQUIRE_MESSAGE(done["type"] == "done", done.dump());
        // Each stage's model made the idle one before it leave: only the vision model is left.
        CHECK(h.counters.asr_loads == 1);
        CHECK(h.counters.asr_destroyed == 1);
        CHECK(h.model("frame_encoder").is_null());
        CHECK(h.model("transcriber").is_null());
        CHECK(h.model("verifier")["state"] == "ready");

        // Everything cached: indexing again and re-tagging load no encoder at all.
        REQUIRE(h.run("index", Json{{"video", video()}})["type"] == "done");
        REQUIRE(h.run("analyze", Json{{"video", video()}, {"stages", {"tags"}}})["type"] == "done");
        CHECK(h.model("frame_encoder").is_null());
    }

    TEST_CASE("the fastest ONNX provider is measured once per model file and remembered") {
        if (!fixtures_available()) return;
        Harness h("emai-mem-providers", Json::object());
        REQUIRE(h.run("index", Json{{"video", video()}})["type"] == "done");
        const fs::path record = h.root / "cache" / "providers" / "failures.json";
        REQUIRE(fs::exists(record));
        const Json j = parse_json(read_text_file(record), "failures.json");
        int fastest = 0;
        for (const auto& [key, value] : j.items()) {
            if (key.starts_with("fastest|")) {
                ++fastest;
                CHECK(value.is_string());
            }
        }
        CHECK(fastest >= 1);  // the image encoder was timed
    }

    TEST_CASE("the memory budget evicts idle models before loading another") {
        if (!fixtures_available()) return;
        // 4 MB budget: the 2 MB transcriber and the 3 MB vision model never fit together.
        Harness h("emai-mem-budget", Json{{"budget_mb", 4}, {"keep_warm_sec", 0}});
        REQUIRE(h.run("index", Json{{"video", video()}})["type"] == "done");
        const Json done = h.run("analyze", Json{{"video", video()}, {"stages", {"speech", "scenes"}}});
        REQUIRE_MESSAGE(done["type"] == "done", done.dump());
        CHECK(done["result"]["stages"] == Json{"speech", "scenes"});
        CHECK(h.counters.asr_loads == 1);
        CHECK(h.counters.asr_destroyed == 1);  // evicted when the vision model loaded
        CHECK(h.model("transcriber").is_null());
        CHECK(h.model("verifier")["state"] == "ready");
    }
}
