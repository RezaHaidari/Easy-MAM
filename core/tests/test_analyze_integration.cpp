// End-to-end "describe everything" analysis and library search on the synthetic
// fixtures, with scripted vision-language and speech backends registered through
// the BackendRegistry (the same way a real backend plugs in).

#include <doctest/doctest.h>

#include <condition_variable>
#include <mutex>
#include <optional>

#include "common/fs.h"
#include "describe/scene_describer.h"
#include "emai/emai.h"
#include "engine/engine.h"

using namespace emai;

namespace {

const fs::path kFixtures = EMAI_FIXTURES_DIR;

bool fixtures_available() {
    return fs::exists(kFixtures / "colors.mp4") && fs::exists(kFixtures / "models" / "fake-clip" / "model.json");
}

std::string video() { return path_to_utf8(kFixtures / "colors.mp4"); }

// Describes a window from the colour of its first frame, like a VLM would describe content.
class ScriptedDescriber final : public IVerifier, public ISceneDescriber {
public:
    std::string id() const override { return "scripted-vlm"; }
    VerifyResult verify(const VerifyRequest&, const CancelToken&) override { return {}; }
    ISceneDescriber* describer() override { return this; }

    int parallelism() const override { return parallel; }
    std::vector<DescribeOutcome> describe_batch(const std::vector<DescribeRequest>& requests,
                                                const CancelToken& cancel) override {
        batch_sizes.push_back(requests.size());
        return ISceneDescriber::describe_batch(requests, cancel);
    }

    SceneDescription describe(const DescribeRequest& r, const CancelToken&) override {
        REQUIRE(!r.frames.empty());
        if (fail_at >= 0 && std::abs(r.start_sec - fail_at) < 0.5) throw Error(ErrorCode::Model, "out of memory");
        CHECK(r.prompt_template.find("{{frames}}") != std::string::npos);
        ++calls;
        frames_seen = static_cast<int>(r.frames.size());
        const ImageRGB8& img = r.frames[0].image;
        long sum[3] = {0, 0, 0};
        for (size_t i = 0; i + 2 < img.pixels.size(); i += 3) {
            for (int c = 0; c < 3; ++c) sum[c] += img.pixels[i + static_cast<size_t>(c)];
        }
        const int dominant = static_cast<int>(std::max_element(sum, sum + 3) - sum);
        SceneDescription d;
        if (dominant == 0) {
            d.summary = "A brown horse is running across a field.";
            d.actions = {"horse running"};
            d.animals = {"horse"};
            d.setting = "field";
        } else if (dominant == 1) {
            d.summary = "Two teams play soccer in a stadium.";
            d.sport = "soccer";
            d.teams = {"Manchester United", "Liverpool"};
            d.score = "2-1";
            d.text = {"MUN 2-1 LIV"};
        } else {
            d.summary = "A man is drinking beer at a bar.";
            d.actions = {"drinking beer"};
            d.people = {"man with a beard"};
            d.safety = {"alcohol"};
        }
        return d;
    }
    int calls = 0;
    int frames_seen = 0;
    int parallel = 1;              // segments it claims to describe well at once
    double fail_at = -1;           // start time of a window whose description fails
    std::vector<size_t> batch_sizes;
};

class ScriptedTranscriber final : public ITranscriber {
public:
    std::string id() const override { return "scripted-asr"; }
    std::vector<TranscriptSegment> transcribe(const std::vector<float>& pcm, const std::string& language,
                                              const std::function<void(double)>& on_progress,
                                              const CancelToken&) override {
        samples = pcm.size();
        this->language = language;
        on_progress(1.0);
        return {{1.0, 3.5, "Welcome to the final match of the season."}};
    }
    size_t samples = 0;
    std::string language;
};

struct Fixture {
    std::shared_ptr<ScriptedDescriber> vlm = std::make_shared<ScriptedDescriber>();
    std::shared_ptr<ScriptedTranscriber> asr = std::make_shared<ScriptedTranscriber>();
    fs::path cache;
    std::unique_ptr<Engine> engine;

    explicit Fixture(const std::string& name, const Json& analysis = Json::object()) {
        cache = fs::temp_directory_path() / name;
        fs::remove_all(cache);
        // A tiny vocabulary the fake CLIP understands (it knows colour words).
        const fs::path vocab = cache / "vocab.json";
        fs::create_directories(cache);
        write_file_atomic(vocab, R"({"templates": ["{}"], "categories": {"color": ["red", "green"]},
                                     "safety": [{"name": "blue", "safety": "violence", "prompts": ["blue"]}]})");
        BackendRegistry registry = BackendRegistry::with_builtins();
        registry.add_verifier("scripted", "test", [this](const ModelSpec&, const RuntimeOptions&) { return vlm; });
        registry.add_transcriber("scripted", "test", [this](const ModelSpec&, const RuntimeOptions&) { return asr; });
        Json config{
            {"cache_dir", path_to_utf8(cache)},
            {"resources_dir", path_to_utf8(fs::path(EMAI_REPO_DIR) / "config")},
            {"log_level", "warn"},
            {"models",
             {{"frame_encoder", path_to_utf8(kFixtures / "models" / "fake-clip")},
              {"verifier", {{"id", "scripted-vlm"}, {"role", "verifier"}, {"backend", "scripted"}}},
              {"transcriber", {{"id", "scripted-asr"}, {"role", "transcriber"}, {"backend", "scripted"}}}}},
            {"pipeline", {{"analysis", Json{{"vocabulary_file", path_to_utf8(vocab)}, {"tag_top_k", 1}}}}}};
        config["pipeline"]["analysis"].merge_patch(analysis);
        engine = std::make_unique<Engine>(EngineConfig::from_json(config), std::move(registry));
    }

    Json run(const std::string& kind, const Json& request, std::vector<Json>* all = nullptr) {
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
        if (kind == "index") engine->start_index(request, sink);
        else if (kind == "analyze") engine->start_analyze(request, sink);
        else engine->start_search(request, sink);
        std::unique_lock lock(m);
        cv.wait(lock, [&] { return terminal.has_value(); });
        return *terminal;
    }
};

std::vector<Json> of_kind(const Json& doc, const std::string& kind) {
    std::vector<Json> out;
    for (const Json& a : doc["annotations"]) {
        if (a["kind"] == kind) out.push_back(a);
    }
    return out;
}

}  // namespace

TEST_SUITE("integration") {
    TEST_CASE("scenes are described in batches, in order, and one failure costs only its scene") {
        if (!fixtures_available()) return;
        Fixture f("emai-it-batches");
        f.vlm->parallel = 2;
        f.vlm->fail_at = 10.0;  // the second window (10-20 s)
        REQUIRE(f.run("index", Json{{"video", video()}})["type"] == "done");
        std::vector<Json> events;
        const Json done = f.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}, {"depth", "standard"}}, &events);
        REQUIRE_MESSAGE(done["type"] == "done", done.dump());
        CHECK(f.vlm->batch_sizes == std::vector<size_t>{2, 1});  // 3 windows, 2 at a time
        const auto scenes = of_kind(done["result"]["analysis"], "scene");
        REQUIRE(scenes.size() == 2);
        CHECK(scenes[0]["start"].get<double>() == doctest::Approx(0.0));
        CHECK(scenes[1]["start"].get<double>() == doctest::Approx(20.0).epsilon(0.05));
        CHECK(std::any_of(events.begin(), events.end(), [](const Json& e) {
            return e["type"] == "warning" && e["message"].get<std::string>().find("out of memory") != std::string::npos;
        }));

        // parallel_scenes caps the batch size (1 = one at a time).
        Fixture one("emai-it-batches-one", Json{{"parallel_scenes", 1}});
        one.vlm->parallel = 4;
        REQUIRE(one.run("index", Json{{"video", video()}})["type"] == "done");
        REQUIRE(one.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}})["type"] == "done");
        CHECK(one.vlm->batch_sizes == std::vector<size_t>{1, 1, 1});
    }

    TEST_CASE("analysis extracts scenes, speech, tags and safety flags") {
        if (!fixtures_available()) return;
        Fixture f("emai-it-analyze");
        std::vector<Json> failed_events;
        const Json not_indexed = f.run("analyze", Json{{"video", video()}}, &failed_events);
        CHECK(not_indexed["type"] == "error");
        CHECK(not_indexed["code"] == "not_indexed");
        // the job's own log lines arrive as events, before the terminal event
        REQUIRE(failed_events.size() >= 2);
        const Json& last_log = failed_events[failed_events.size() - 2];
        CHECK(last_log["type"] == "log");
        CHECK(last_log["level"] == "error");
        CHECK(last_log["message"].get<std::string>().find("not indexed") != std::string::npos);

        REQUIRE(f.run("index", Json{{"video", video()}})["type"] == "done");
        std::vector<Json> events;
        const Json done = f.run("analyze", Json{{"video", video()}, {"depth", "standard"}, {"language", "en"}}, &events);
        REQUIRE_MESSAGE(done["type"] == "done", done.dump());
        const Json& result = done["result"];
        CHECK(result["stages"] == Json{"tags", "speech", "scenes"});
        const Json& doc = result["analysis"];

        // scenes: one per shot (standard depth, shots of 10 s < 15 s), 3 frames each
        const auto scenes = of_kind(doc, "scene");
        REQUIRE(scenes.size() == 3);
        CHECK(f.vlm->frames_seen == 3);
        CHECK(scenes[0]["start"].get<double>() == doctest::Approx(0.0));
        CHECK(scenes[0]["end"].get<double>() == doctest::Approx(10.0).epsilon(0.05));
        CHECK(scenes[0]["text"] == "A brown horse is running across a field.");
        CHECK(scenes[1]["data"]["teams"] == Json{"Manchester United", "Liverpool"});
        CHECK(scenes[1]["data"]["score"] == "2-1");

        // speech: the whole audio track was decoded at 16 kHz
        CHECK(f.asr->samples == doctest::Approx(30 * 16000).epsilon(0.05));
        CHECK(f.asr->language == "en");
        const auto speech = of_kind(doc, "speech");
        REQUIRE(speech.size() == 1);
        CHECK(speech[0]["start"] == 1.0);

        // tags from the frame encoder, safety from both the vocabulary and the VLM
        const auto tags = of_kind(doc, "tag");
        REQUIRE(tags.size() == 2);
        CHECK(tags[0]["label"] == "red");
        CHECK(tags[0]["end"].get<double>() == doctest::Approx(10.0).epsilon(0.1));
        CHECK(tags[1]["label"] == "green");
        const auto safety = of_kind(doc, "safety");
        REQUIRE(safety.size() == 2);
        for (const Json& s : safety) CHECK(s["start"].get<double>() == doctest::Approx(20.0).epsilon(0.1));
        CHECK(std::any_of(safety.begin(), safety.end(), [](const Json& s) { return s["label"] == "alcohol"; }));
        CHECK(std::any_of(safety.begin(), safety.end(), [](const Json& s) { return s["label"] == "violence"; }));

        // annotations were streamed and keywords aggregated
        CHECK(std::count_if(events.begin(), events.end(), [](const Json& e) { return e["type"] == "annotation"; }) ==
              static_cast<long>(doc["annotations"].size()));
        CHECK(std::any_of(doc["keywords"].begin(), doc["keywords"].end(),
                          [](const Json& k) { return k["keyword"] == "manchester united"; }));

        // stored and readable through the C API-facing call
        CHECK(f.engine->get_analysis(Json{{"video", video()}}) == doc);

        // re-running one stage keeps the others
        const Json again = f.run("analyze", Json{{"video", video()}, {"depth", "quick"}, {"stages", {"scenes"}}});
        REQUIRE(again["type"] == "done");
        CHECK(of_kind(again["result"]["analysis"], "scene").size() == 3);  // quick: 30 s / 10 s windows
        CHECK(of_kind(again["result"]["analysis"], "speech").size() == 1);
        CHECK(of_kind(again["result"]["analysis"], "tag").size() == 2);

        CHECK(f.run("analyze", Json{{"video", video()}, {"depth", "extreme"}})["type"] == "error");
    }

    TEST_CASE("library search fuses descriptions, speech, tags and visual evidence") {
        if (!fixtures_available()) return;
        Fixture f("emai-it-search");
        REQUIRE(f.run("index", Json{{"video", video()}})["type"] == "done");
        REQUIRE(f.run("analyze", Json{{"video", video()}})["type"] == "done");

        auto top = [&](const std::string& query, Json extra = Json::object()) {
            Json req{{"query", query}};
            req.merge_patch(extra);
            const Json e = f.run("search", req);
            REQUIRE_MESSAGE(e["type"] == "done", e.dump());
            return e["result"];
        };

        const Json horse = top("horses running");  // stemming: horses/running ~ horse/running
        REQUIRE(!horse["hits"].empty());
        CHECK(horse["videos_searched"] == 1);
        CHECK(horse["hits"][0]["video"] == video());
        CHECK(horse["hits"][0]["start"].get<double>() == doctest::Approx(0.0));
        CHECK(horse["hits"][0]["sources"].get<std::vector<std::string>>() == std::vector<std::string>{"scene"});

        const Json team = top("Manchester");
        REQUIRE(!team["hits"].empty());
        CHECK(team["hits"][0]["start"].get<double>() == doctest::Approx(10.0).epsilon(0.05));

        const Json speech = top("final match");
        REQUIRE(!speech["hits"].empty());
        CHECK(speech["hits"][0]["matches"][0]["kind"] == "speech");

        const Json drinking = top("someone drinking", Json{{"kinds", {"scene", "safety"}}});
        REQUIRE(!drinking["hits"].empty());
        CHECK(drinking["hits"][0]["start"].get<double>() == doctest::Approx(20.0).epsilon(0.05));

        // "blue" was never described in words: found visually and by the vocabulary tag
        const Json blue = top("blue");
        REQUIRE(!blue["hits"].empty());
        const auto sources = blue["hits"][0]["sources"].get<std::vector<std::string>>();
        CHECK(std::find(sources.begin(), sources.end(), "visual") != sources.end());
        CHECK(blue["hits"][0]["start"].get<double>() == doctest::Approx(20.0).epsilon(0.05));

        CHECK(top("blue", Json{{"visual", false}, {"kinds", {"scene"}}})["hits"].empty());
        CHECK(top("elephant", Json{{"visual", false}})["hits"].empty());
        CHECK(f.run("search", Json{{"query", " "}})["type"] == "error");
    }

    TEST_CASE("C API exposes analysis and search") {
        if (!fixtures_available()) return;
        {
            Fixture f("emai-it-capi-analysis");  // populate the cache through the C++ engine
            REQUIRE(f.run("index", Json{{"video", video()}})["type"] == "done");
            REQUIRE(f.run("analyze", Json{{"video", video()}, {"stages", {"scenes"}}})["type"] == "done");
        }
        const Json config{{"cache_dir", path_to_utf8(fs::temp_directory_path() / "emai-it-capi-analysis")},
                          {"log_level", "warn"}};
        char* err = nullptr;
        emai_engine* engine = emai_engine_create(config.dump().c_str(), &err);
        REQUIRE(engine != nullptr);
        char* out = emai_get_analysis(engine, Json{{"video", video()}}.dump().c_str());
        const Json env = Json::parse(out);
        emai_string_free(out);
        CHECK(env["ok"] == true);
        CHECK(of_kind(env["analysis"], "scene").size() == 3);

        struct State {
            std::mutex m;
            std::condition_variable cv;
            std::optional<Json> terminal;
        } state;
        auto cb = [](emai_job_id, char* event, void* user) {
            auto* s = static_cast<State*>(user);
            const Json e = Json::parse(event);
            emai_string_free(event);
            const std::string t = e.value("type", "");
            if (t == "done" || t == "error" || t == "cancelled") {
                std::lock_guard lock(s->m);
                s->terminal = e;
                s->cv.notify_all();
            }
        };
        // No frame encoder configured: lexical search still works.
        CHECK(emai_search(engine, R"({"query": "horse"})", cb, &state) > 0);
        {
            std::unique_lock lock(state.m);
            state.cv.wait(lock, [&] { return state.terminal.has_value(); });
        }
        REQUIRE_MESSAGE(state.terminal->value("type", "") == "done", state.terminal->dump());
        CHECK((*state.terminal)["result"]["hits"].size() == 1);
        emai_engine_destroy(engine);
    }
}
