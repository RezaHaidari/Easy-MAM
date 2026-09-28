#include "config/pipeline_config.h"

#include <algorithm>

#include "common/error.h"

namespace emai {
namespace {

SmoothingFilter parse_filter(const std::string& s) {
    if (s == "none") return SmoothingFilter::None;
    if (s == "median") return SmoothingFilter::Median;
    if (s == "mean" || s == "moving_average") return SmoothingFilter::Mean;
    throw Error(ErrorCode::InvalidArgument, "smoothing.filter must be none|median|mean, got '" + s + "'");
}

std::string filter_name(SmoothingFilter f) {
    switch (f) {
        case SmoothingFilter::None: return "none";
        case SmoothingFilter::Median: return "median";
        case SmoothingFilter::Mean: return "mean";
    }
    return "median";
}

DecisionMethod parse_method(const std::string& s) {
    if (s == "threshold") return DecisionMethod::Threshold;
    if (s == "hysteresis") return DecisionMethod::Hysteresis;
    if (s == "viterbi" || s == "hmm") return DecisionMethod::Viterbi;
    throw Error(ErrorCode::InvalidArgument, "smoothing.method must be threshold|hysteresis|viterbi, got '" + s + "'");
}

std::string method_name(DecisionMethod m) {
    switch (m) {
        case DecisionMethod::Threshold: return "threshold";
        case DecisionMethod::Hysteresis: return "hysteresis";
        case DecisionMethod::Viterbi: return "viterbi";
    }
    return "viterbi";
}

void require(bool ok, const char* message) {
    if (!ok) throw Error(ErrorCode::InvalidArgument, message);
}

DepthOptions parse_depth(const Json& j, DepthOptions d) {
    d.use_shots = get_or(j, "use_shots", d.use_shots);
    d.max_window_sec = std::max(1.0, get_or(j, "max_window_sec", d.max_window_sec));
    d.min_window_sec = get_or(j, "min_window_sec", d.min_window_sec);
    d.frames = std::clamp(get_or(j, "frames", d.frames), 1, 16);
    return d;
}

Json depth_json(const DepthOptions& d) {
    return Json{{"use_shots", d.use_shots}, {"max_window_sec", d.max_window_sec}, {"min_window_sec", d.min_window_sec},
                {"frames", d.frames}};
}

ImageDepthOptions parse_image_depth(const Json& j, ImageDepthOptions d) {
    d.objects = get_or(j, "objects", d.objects);
    d.image_max_side = std::clamp(get_or(j, "image_max_side", d.image_max_side), 224, 2048);
    d.max_objects = std::clamp(get_or(j, "max_objects", d.max_objects), 0, 100);
    return d;
}

Json image_depth_json(const ImageDepthOptions& d) {
    return Json{{"objects", d.objects}, {"image_max_side", d.image_max_side}, {"max_objects", d.max_objects}};
}

}  // namespace

const ImageDepthOptions& ImageOptions::depth(const std::string& name) const {
    if (name == "quick") return quick;
    if (name == "deep") return deep;
    if (name.empty() || name == "standard") return standard;
    throw Error(ErrorCode::InvalidArgument, "unknown image depth '" + name + "' (quick, standard, deep)");
}

const DepthOptions& AnalysisOptions::depth(const std::string& name) const {
    if (name == "quick") return quick;
    if (name == "deep") return deep;
    if (name.empty() || name == "standard") return standard;
    throw Error(ErrorCode::InvalidArgument, "depth must be quick|standard|deep, got '" + name + "'");
}

PipelineConfig PipelineConfig::from_json(const Json& j) {
    PipelineConfig c;
    warn_unknown_keys(j, {"indexing", "scoring", "smoothing", "segments", "verification", "analysis", "images"}, "pipeline");

    const Json ix = get_or<Json>(j, "indexing", Json::object());
    warn_unknown_keys(ix, {"decoder", "fps", "hwaccel", "decode_max_side", "thumbnails", "proxy"}, "pipeline.indexing");
    c.indexing.decoder = get_or(ix, "decoder", c.indexing.decoder);
    c.indexing.fps = get_or(ix, "fps", c.indexing.fps);
    c.indexing.hwaccel = get_or(ix, "hwaccel", c.indexing.hwaccel);
    c.indexing.decode_max_side = get_or(ix, "decode_max_side", c.indexing.decode_max_side);
    const Json th = get_or<Json>(ix, "thumbnails", Json::object());
    c.indexing.thumbnails.enabled = get_or(th, "enabled", c.indexing.thumbnails.enabled);
    c.indexing.thumbnails.max_count = get_or(th, "max_count", c.indexing.thumbnails.max_count);
    c.indexing.thumbnails.min_interval_sec = get_or(th, "min_interval_sec", c.indexing.thumbnails.min_interval_sec);
    c.indexing.thumbnails.height = get_or(th, "height", c.indexing.thumbnails.height);
    const Json px = get_or<Json>(ix, "proxy", Json::object());
    warn_unknown_keys(px, {"enabled", "height", "max_fps", "quality", "audio", "encoder", "keyframe_sec", "use_for_analysis"},
                      "pipeline.indexing.proxy");
    ProxyOptions& po = c.indexing.proxy;
    po.enabled = get_or(px, "enabled", po.enabled);
    po.height = get_or(px, "height", po.height);
    po.max_fps = get_or(px, "max_fps", po.max_fps);
    po.quality = get_or(px, "quality", po.quality);
    po.audio = get_or(px, "audio", po.audio);
    po.encoder = get_or(px, "encoder", po.encoder);
    po.keyframe_sec = get_or(px, "keyframe_sec", po.keyframe_sec);
    po.use_for_analysis = get_or(px, "use_for_analysis", po.use_for_analysis);
    require(po.height >= 144 && po.height <= 2160, "indexing.proxy.height must be in [144, 2160]");
    require(po.max_fps >= 0 && po.max_fps <= 120, "indexing.proxy.max_fps must be in [0, 120]");
    require(po.quality == "low" || po.quality == "standard" || po.quality == "high",
            "indexing.proxy.quality must be low, standard or high");
    require(po.keyframe_sec > 0 && po.keyframe_sec <= 10, "indexing.proxy.keyframe_sec must be in (0, 10]");
    require(c.indexing.fps > 0.0 && c.indexing.fps <= 30.0, "indexing.fps must be in (0, 30]");
    require(c.indexing.decode_max_side >= 64, "indexing.decode_max_side must be >= 64");

    const Json sc = get_or<Json>(j, "scoring", Json::object());
    warn_unknown_keys(sc, {"background_prompts_file", "background_prompts", "calibration"}, "pipeline.scoring");
    c.scoring.background_prompts_file = get_or(sc, "background_prompts_file", c.scoring.background_prompts_file);
    c.scoring.background_prompts = get_or(sc, "background_prompts", c.scoring.background_prompts);
    c.scoring.calibration = get_or<Json>(sc, "calibration", c.scoring.calibration);

    const Json sm = get_or<Json>(j, "smoothing", Json::object());
    warn_unknown_keys(sm, {"filter", "window_sec", "method", "threshold", "viterbi", "hysteresis"}, "pipeline.smoothing");
    c.smoothing.filter = parse_filter(get_or<std::string>(sm, "filter", filter_name(c.smoothing.filter)));
    c.smoothing.window_sec = get_or(sm, "window_sec", c.smoothing.window_sec);
    c.smoothing.method = parse_method(get_or<std::string>(sm, "method", method_name(c.smoothing.method)));
    c.smoothing.threshold = get_or(sm, "threshold", c.smoothing.threshold);
    const Json vit = get_or<Json>(sm, "viterbi", Json::object());
    c.smoothing.switch_penalty = get_or(vit, "switch_penalty", c.smoothing.switch_penalty);
    const Json hy = get_or<Json>(sm, "hysteresis", Json::object());
    c.smoothing.enter = get_or(hy, "enter", c.smoothing.enter);
    c.smoothing.exit = get_or(hy, "exit", c.smoothing.exit);
    require(c.smoothing.threshold > 0.0 && c.smoothing.threshold < 1.0, "smoothing.threshold must be in (0, 1)");
    require(c.smoothing.exit <= c.smoothing.enter, "smoothing.hysteresis.exit must be <= enter");
    require(c.smoothing.switch_penalty >= 0.0, "smoothing.viterbi.switch_penalty must be >= 0");

    const Json sg = get_or<Json>(j, "segments", Json::object());
    warn_unknown_keys(sg, {"min_duration_sec", "merge_gap_sec", "snap_to_shots", "snap_tolerance_sec"}, "pipeline.segments");
    c.segments.min_duration_sec = get_or(sg, "min_duration_sec", c.segments.min_duration_sec);
    c.segments.merge_gap_sec = get_or(sg, "merge_gap_sec", c.segments.merge_gap_sec);
    c.segments.snap_to_shots = get_or(sg, "snap_to_shots", c.segments.snap_to_shots);
    c.segments.snap_tolerance_sec = get_or(sg, "snap_tolerance_sec", c.segments.snap_tolerance_sec);

    const Json vf = get_or<Json>(j, "verification", Json::object());
    warn_unknown_keys(vf, {"enabled", "frames_per_segment", "max_segments", "image_max_side", "refine_bounds", "prompt_file"},
                      "pipeline.verification");
    c.verification.enabled = get_or(vf, "enabled", c.verification.enabled);
    c.verification.frames_per_segment = get_or(vf, "frames_per_segment", c.verification.frames_per_segment);
    c.verification.max_segments = get_or(vf, "max_segments", c.verification.max_segments);
    c.verification.image_max_side = get_or(vf, "image_max_side", c.verification.image_max_side);
    c.verification.refine_bounds = get_or(vf, "refine_bounds", c.verification.refine_bounds);
    c.verification.prompt_file = get_or(vf, "prompt_file", c.verification.prompt_file);
    c.verification.frames_per_segment = std::clamp(c.verification.frames_per_segment, 1, 32);
    require(c.verification.max_segments >= 0, "verification.max_segments must be >= 0");

    const Json an = get_or<Json>(j, "analysis", Json::object());
    warn_unknown_keys(an, {"vocabulary_file", "tag_threshold", "tag_min_duration_sec", "tag_top_k", "describe_prompt_file",
                           "speech_language", "parallel_scenes", "depths"}, "pipeline.analysis");
    c.analysis.vocabulary_file = get_or(an, "vocabulary_file", c.analysis.vocabulary_file);
    c.analysis.tag_threshold = get_or(an, "tag_threshold", c.analysis.tag_threshold);
    c.analysis.tag_min_duration_sec = get_or(an, "tag_min_duration_sec", c.analysis.tag_min_duration_sec);
    c.analysis.tag_top_k = get_or(an, "tag_top_k", c.analysis.tag_top_k);
    c.analysis.describe_prompt_file = get_or(an, "describe_prompt_file", c.analysis.describe_prompt_file);
    c.analysis.speech_language = get_or(an, "speech_language", c.analysis.speech_language);
    if (an.contains("parallel_scenes") && an["parallel_scenes"].is_number_integer()) {
        c.analysis.parallel_scenes = std::clamp(an["parallel_scenes"].get<int>(), 0, 8);
    }  // "auto" (or anything else) = 0
    const Json depths = get_or<Json>(an, "depths", Json::object());
    c.analysis.quick = parse_depth(get_or<Json>(depths, "quick", Json::object()), c.analysis.quick);
    c.analysis.standard = parse_depth(get_or<Json>(depths, "standard", Json::object()), c.analysis.standard);
    c.analysis.deep = parse_depth(get_or<Json>(depths, "deep", Json::object()), c.analysis.deep);
    const Json im = get_or<Json>(j, "images", Json::object());
    warn_unknown_keys(im, {"prompt_file", "locate_prompt_file", "decode_max_side", "mask_max_side", "depths"},
                      "pipeline.images");
    c.images.prompt_file = get_or(im, "prompt_file", c.images.prompt_file);
    c.images.locate_prompt_file = get_or(im, "locate_prompt_file", c.images.locate_prompt_file);
    c.images.decode_max_side = std::clamp(get_or(im, "decode_max_side", c.images.decode_max_side), 256, 8192);
    c.images.mask_max_side = std::clamp(get_or(im, "mask_max_side", c.images.mask_max_side), 64, 4096);
    const Json idepths = get_or<Json>(im, "depths", Json::object());
    c.images.quick = parse_image_depth(get_or<Json>(idepths, "quick", Json::object()), c.images.quick);
    c.images.standard = parse_image_depth(get_or<Json>(idepths, "standard", Json::object()), c.images.standard);
    c.images.deep = parse_image_depth(get_or<Json>(idepths, "deep", Json::object()), c.images.deep);
    require(c.analysis.tag_top_k >= 1, "analysis.tag_top_k must be >= 1");
    require(c.analysis.tag_threshold > 0.0 && c.analysis.tag_threshold < 1.0, "analysis.tag_threshold must be in (0, 1)");
    return c;
}

Json PipelineConfig::to_json() const {
    Json scoring{{"background_prompts_file", this->scoring.background_prompts_file},
                 {"calibration", this->scoring.calibration}};
    if (!this->scoring.background_prompts.empty()) scoring["background_prompts"] = this->scoring.background_prompts;
    return Json{
        {"indexing",
         {{"decoder", indexing.decoder},
          {"fps", indexing.fps},
          {"hwaccel", indexing.hwaccel},
          {"decode_max_side", indexing.decode_max_side},
          {"thumbnails",
           {{"enabled", indexing.thumbnails.enabled},
            {"max_count", indexing.thumbnails.max_count},
            {"min_interval_sec", indexing.thumbnails.min_interval_sec},
            {"height", indexing.thumbnails.height}}},
          {"proxy",
           {{"enabled", indexing.proxy.enabled},
            {"height", indexing.proxy.height},
            {"max_fps", indexing.proxy.max_fps},
            {"quality", indexing.proxy.quality},
            {"audio", indexing.proxy.audio},
            {"encoder", indexing.proxy.encoder},
            {"keyframe_sec", indexing.proxy.keyframe_sec},
            {"use_for_analysis", indexing.proxy.use_for_analysis}}}}},
        {"scoring", scoring},
        {"smoothing",
         {{"filter", filter_name(smoothing.filter)},
          {"window_sec", smoothing.window_sec},
          {"method", method_name(smoothing.method)},
          {"threshold", smoothing.threshold},
          {"viterbi", {{"switch_penalty", smoothing.switch_penalty}}},
          {"hysteresis", {{"enter", smoothing.enter}, {"exit", smoothing.exit}}}}},
        {"segments",
         {{"min_duration_sec", segments.min_duration_sec},
          {"merge_gap_sec", segments.merge_gap_sec},
          {"snap_to_shots", segments.snap_to_shots},
          {"snap_tolerance_sec", segments.snap_tolerance_sec}}},
        {"verification",
         {{"enabled", verification.enabled},
          {"frames_per_segment", verification.frames_per_segment},
          {"max_segments", verification.max_segments},
          {"image_max_side", verification.image_max_side},
          {"refine_bounds", verification.refine_bounds},
          {"prompt_file", verification.prompt_file}}},
        {"analysis",
         {{"vocabulary_file", analysis.vocabulary_file},
          {"tag_threshold", analysis.tag_threshold},
          {"tag_min_duration_sec", analysis.tag_min_duration_sec},
          {"tag_top_k", analysis.tag_top_k},
          {"describe_prompt_file", analysis.describe_prompt_file},
          {"speech_language", analysis.speech_language},
          {"parallel_scenes", analysis.parallel_scenes == 0 ? Json("auto") : Json(analysis.parallel_scenes)},
          {"depths",
           {{"quick", depth_json(analysis.quick)},
            {"standard", depth_json(analysis.standard)},
            {"deep", depth_json(analysis.deep)}}}}},
        {"images",
         {{"prompt_file", images.prompt_file},
          {"locate_prompt_file", images.locate_prompt_file},
          {"decode_max_side", images.decode_max_side},
          {"mask_max_side", images.mask_max_side},
          {"depths",
           {{"quick", image_depth_json(images.quick)},
            {"standard", image_depth_json(images.standard)},
            {"deep", image_depth_json(images.deep)}}}}},
    };
}

}  // namespace emai
