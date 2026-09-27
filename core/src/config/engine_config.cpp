#include "config/engine_config.h"

#include <algorithm>

#include "common/error.h"

namespace emai {

EngineConfig EngineConfig::from_json(const Json& j) {
    if (!j.is_object()) throw Error(ErrorCode::InvalidArgument, "engine config must be a JSON object");
    warn_unknown_keys(j, {"cache_dir", "resources_dir", "log_level", "runtime", "models", "pipeline"}, "engine config");

    EngineConfig c;
    const std::string cache = get_or<std::string>(j, "cache_dir", "");
    if (cache.empty()) throw Error(ErrorCode::InvalidArgument, "engine config: 'cache_dir' is required");
    c.cache_dir = path_from_utf8(cache);
    c.runtime.provider_cache_dir = c.cache_dir / "providers";
    c.resources_dir = path_from_utf8(get_or<std::string>(j, "resources_dir", ""));
    c.log_level = parse_log_level(get_or<std::string>(j, "log_level", "info"));

    const Json rt = get_or<Json>(j, "runtime", Json::object());
    warn_unknown_keys(rt, {"onnx_providers", "onnx_threads", "llama_threads", "llama_gpu_layers", "memory"}, "runtime");
    const Json mem = get_or<Json>(rt, "memory", Json::object());
    warn_unknown_keys(mem, {"keep_warm_sec", "context_idle_sec", "budget_mb", "index_cache_mb", "onnx_cpu_arena"},
                      "runtime.memory");
    MemoryOptions& mo = c.runtime.memory;
    mo.keep_warm_sec = std::max(0, get_or(mem, "keep_warm_sec", mo.keep_warm_sec));
    mo.context_idle_sec = std::max(0, get_or(mem, "context_idle_sec", mo.context_idle_sec));
    mo.budget_mb = get_or(mem, "budget_mb", mo.budget_mb);
    mo.index_cache_mb = std::max<int64_t>(0, get_or(mem, "index_cache_mb", mo.index_cache_mb));
    mo.onnx_cpu_arena = get_or(mem, "onnx_cpu_arena", mo.onnx_cpu_arena);
    c.runtime.onnx_providers = get_or(rt, "onnx_providers", c.runtime.onnx_providers);
    c.runtime.onnx_threads = get_or(rt, "onnx_threads", c.runtime.onnx_threads);
    c.runtime.llama_threads = get_or(rt, "llama_threads", c.runtime.llama_threads);
    if (rt.contains("llama_gpu_layers") && !rt["llama_gpu_layers"].is_null()) {
        c.runtime.llama_gpu_layers = rt["llama_gpu_layers"].get<int>();
    }

    const Json models = get_or<Json>(j, "models", Json::object());
    warn_unknown_keys(models, {"frame_encoder", "shot_detector", "verifier", "transcriber"}, "models");
    c.frame_encoder = get_or<Json>(models, "frame_encoder", Json());
    if (models.contains("shot_detector") && !models["shot_detector"].is_null()) {
        c.shot_detector = models["shot_detector"];
    }
    c.verifier = get_or<Json>(models, "verifier", Json());
    c.transcriber = get_or<Json>(models, "transcriber", Json());

    c.pipeline_json = get_or<Json>(j, "pipeline", Json::object());
    c.pipeline = PipelineConfig::from_json(c.pipeline_json);
    return c;
}

PipelineConfig EngineConfig::pipeline_with(const Json& overrides) const {
    if (overrides.is_null() || (overrides.is_object() && overrides.empty())) return pipeline;
    Json merged = pipeline_json;
    merged.merge_patch(overrides);
    return PipelineConfig::from_json(merged);
}

fs::path EngineConfig::resource(std::string_view relative) const {
    fs::path p = path_from_utf8(relative);
    if (p.is_relative()) p = resources_dir / p;
    return p;
}

}  // namespace emai
