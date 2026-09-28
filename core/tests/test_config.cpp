#include <doctest/doctest.h>

#include "common/error.h"
#include "common/fs.h"
#include "config/engine_config.h"
#include "config/model_spec.h"
#include "config/pipeline_config.h"

using namespace emai;

TEST_CASE("pipeline defaults match config/pipeline.defaults.json") {
    const fs::path file = fs::path(EMAI_REPO_DIR) / "config" / "pipeline.defaults.json";
    const Json from_file = parse_json(read_text_file(file), "pipeline.defaults.json");
    const Json defaults = PipelineConfig{}.to_json();
    CHECK(PipelineConfig::from_json(from_file).to_json() == defaults);
    CHECK(from_file == defaults);
}

TEST_CASE("pipeline config validation") {
    CHECK_THROWS_AS(PipelineConfig::from_json(Json{{"indexing", {{"fps", 0}}}}), Error);
    CHECK_THROWS_AS(PipelineConfig::from_json(Json{{"smoothing", {{"method", "magic"}}}}), Error);
    CHECK_THROWS_AS(PipelineConfig::from_json(Json{{"smoothing", {{"hysteresis", {{"enter", 0.3}, {"exit", 0.6}}}}}}),
                    Error);
    const auto c = PipelineConfig::from_json(Json{{"smoothing", {{"method", "hysteresis"}}}, {"indexing", {{"fps", 2}}}});
    CHECK(c.smoothing.method == DecisionMethod::Hysteresis);
    CHECK(c.indexing.fps == 2.0);
}

TEST_CASE("engine config merges per-request overrides") {
    const Json j{{"cache_dir", "/tmp/x"}, {"pipeline", {{"segments", {{"min_duration_sec", 4.0}}}}}};
    const EngineConfig c = EngineConfig::from_json(j);
    CHECK(c.pipeline.segments.min_duration_sec == 4.0);
    const PipelineConfig p = c.pipeline_with(Json{{"segments", {{"merge_gap_sec", 1.0}}}});
    CHECK(p.segments.min_duration_sec == 4.0);
    CHECK(p.segments.merge_gap_sec == 1.0);
    CHECK(c.shot_detector["backend"] == "histogram");
    CHECK(c.verifier.is_null());
    CHECK_THROWS_AS(EngineConfig::from_json(Json::object()), Error);
}

TEST_CASE("model specs load from a folder or inline") {
    const fs::path dir = fs::temp_directory_path() / "emai-test-spec";
    fs::create_directories(dir);
    write_file_atomic(dir / "model.json", R"({"id":"m1","role":"frame_encoder","backend":"onnx_clip","params":{"image_model":"x.onnx"}})");
    const ModelSpec s = load_model_spec(Json(path_to_utf8(dir)), roles::kFrameEncoder);
    CHECK(s.id == "m1");
    CHECK(s.dir == dir);
    CHECK_THROWS_AS(s.file("image_model"), Error);  // file does not exist
    CHECK_THROWS_AS(load_model_spec(Json(path_to_utf8(dir)), roles::kVerifier), Error);

    const ModelSpec inline_spec = load_model_spec(Json{{"backend", "histogram"}}, roles::kShotDetector);
    CHECK(inline_spec.id == "histogram");
    CHECK(inline_spec.role == "shot_detector");
    fs::remove_all(dir);
}

TEST_CASE("bundled model catalog entries are valid specs") {
    const fs::path file = fs::path(EMAI_REPO_DIR) / "config" / "models.catalog.json";
    const Json catalog = parse_json(read_text_file(file), "catalog");
    REQUIRE(catalog["models"].size() > 0);
    for (const Json& m : catalog["models"]) {
        const ModelSpec s = load_model_spec(m, "");
        CHECK(!s.id.empty());
        CHECK((s.role == "frame_encoder" || s.role == "verifier" || s.role == "shot_detector" || s.role == "transcriber" ||
               s.role == "segmenter"));
    }
}
