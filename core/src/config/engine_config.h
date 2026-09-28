#pragma once

#include <optional>
#include <string>
#include <vector>

#include "common/fs.h"
#include "common/log.h"
#include "config/json_util.h"
#include "config/pipeline_config.h"

namespace emai {

// How loaded models and caches use memory.
//   active - a job is using the model
//   ready  - loaded and idle: the next job starts immediately
//   light  - idle for context_idle_sec: large working buffers (VLM context / KV cache)
//            are released, weights stay loaded; the next job re-creates them quickly
//   unloaded after keep_warm_sec of idleness (0 = keep loaded until trimmed)
struct MemoryOptions {
    int keep_warm_sec = 900;
    int context_idle_sec = 60;
    // Total size of loaded models before idle ones are evicted to load another:
    // 0 = automatic (60% of physical memory), < 0 = unlimited.
    int64_t budget_mb = 0;
    int64_t index_cache_mb = 256;  // frame-embedding indexes kept for fast repeat searches
    bool onnx_cpu_arena = false;   // ORT's CPU arena never shrinks; off returns memory after each run
    // Keep only one model loaded while another loads (idle ones are unloaded first).
    // Unset = automatic: on when physical memory is 16 GB or less (unified memory
    // shared with the GPU fills up quickly).
    std::optional<bool> exclusive_models;
    // Models smaller than this neither evict others nor get evicted by exclusive_models
    // (a mask model or a light encoder costs little and is used between the large ones).
    int64_t small_model_mb = 512;
    // Near-lossless memory/speed savers: 8-bit KV cache for the vision-language model,
    // the fp16 text encoder when one is installed, and a reusable prompt prefix. Outputs
    // can differ very slightly from the exact path. Unset = automatic: on at 8 GB or less.
    std::optional<bool> near_lossless;

    bool exclusive() const;
    bool near_lossless_enabled() const;
};

// Hardware/runtime knobs shared by all backends.
struct RuntimeOptions {
    // ONNX Runtime execution providers in priority order; "auto" picks the best
    // available one for the platform and always falls back to CPU.
    std::vector<std::string> onnx_providers{"auto"};
    int onnx_threads = 0;                    // 0 = ORT default
    int llama_threads = 0;                   // 0 = hardware concurrency
    std::optional<int> llama_gpu_layers;     // overrides the model's n_gpu_layers when set
    MemoryOptions memory;
    // Compiled-model caches of execution providers (CoreML) and the record of
    // provider/model combinations that failed before; set from cache_dir.
    fs::path provider_cache_dir;
};

// Top-level configuration passed to emai_engine_create().
struct EngineConfig {
    fs::path cache_dir;      // per-video indexes live here
    fs::path resources_dir;  // prompts and other bundled resources
    LogLevel log_level = LogLevel::Info;
    RuntimeOptions runtime;

    // Active model per role: folder path, inline object, or null.
    Json frame_encoder;
    Json shot_detector = Json{{"backend", "histogram"}};
    Json verifier;     // null = no verification ("Fast" mode only); also describes scenes
    Json transcriber;  // null = no speech transcript
    Json segmenter;    // null = no object masks for images

    Json pipeline_json = Json::object();  // raw pipeline section (base for per-request overrides)
    PipelineConfig pipeline;

    static EngineConfig from_json(const Json& j);

    // Merge a per-request override (JSON merge patch) over the engine pipeline.
    PipelineConfig pipeline_with(const Json& overrides) const;

    fs::path resource(std::string_view relative) const;
};

}  // namespace emai
