#pragma once

#include <string>
#include <string_view>

#include "common/fs.h"
#include "config/json_util.h"

namespace emai {

// Roles a model can play in the pipeline.
namespace roles {
inline constexpr std::string_view kFrameEncoder = "frame_encoder";
inline constexpr std::string_view kShotDetector = "shot_detector";
inline constexpr std::string_view kVerifier = "verifier";
inline constexpr std::string_view kTranscriber = "transcriber";
inline constexpr std::string_view kSegmenter = "segmenter";
}  // namespace roles

// Self-describing model package: the content of a model folder's model.json
// (or an inline object for built-in backends). `params` is owned and validated
// by the backend named in `backend`, so new backends need no schema changes here.
struct ModelSpec {
    std::string id;
    std::string name;
    std::string role;
    std::string backend;
    fs::path dir;  // folder holding the model files; empty for built-ins
    Json params = Json::object();

    // Resolve a file named in params (relative to dir); throws NotFound if missing.
    fs::path file(std::string_view param_key, std::string_view fallback_name = {}) const;

    Json to_json() const;
};

// Accepts either a path string (folder containing model.json) or an inline object
// {"backend": ..., "params": {...}, "dir": optional}. `expected_role` is checked when set.
ModelSpec load_model_spec(const Json& ref, std::string_view expected_role);

}  // namespace emai

namespace emai {

// Resolve a file name relative to the model folder; throws NotFound if missing.
fs::path resolve_model_file(const ModelSpec& spec, std::string_view name);

}  // namespace emai
