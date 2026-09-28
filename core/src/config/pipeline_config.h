#pragma once

#include <string>
#include <vector>

#include "config/json_util.h"

namespace emai {

struct ThumbnailOptions {
    bool enabled = true;
    int max_count = 120;
    double min_interval_sec = 2.0;
    int height = 90;
};

// Lightweight MP4 copy of each video. Built once while indexing; the AI pipeline
// decodes it instead of the original (4K decoding costs ~36x more than 480p), and
// the app plays it for preview.
struct ProxyOptions {
    bool enabled = true;
    int height = 480;               // short side in pixels (480 = 854x480 for 16:9)
    double max_fps = 30;            // 0 = keep the source rate
    std::string quality = "standard";  // low | standard | high
    bool audio = true;
    std::string encoder = "auto";   // auto or an FFmpeg H.264 encoder name
    double keyframe_sec = 1.0;      // short GOP: every seek is fast
    bool use_for_analysis = true;   // decode the proxy (not the original) for indexing and AI stages
};

struct IndexingOptions {
    std::string decoder = "ffmpeg";
    double fps = 1.0;
    std::string hwaccel = "auto";
    int decode_max_side = 512;
    ThumbnailOptions thumbnails;
    ProxyOptions proxy;
};

struct ScoringOptions {
    std::string background_prompts_file = "prompts/background.en.json";
    std::vector<std::string> background_prompts;  // inline prompts take precedence over the file
    Json calibration = "model";                   // "model" or a calibration object (see Calibration)
};

enum class SmoothingFilter { None, Median, Mean };
enum class DecisionMethod { Threshold, Hysteresis, Viterbi };

struct SmoothingOptions {
    SmoothingFilter filter = SmoothingFilter::Median;
    double window_sec = 3.0;
    DecisionMethod method = DecisionMethod::Viterbi;
    double threshold = 0.5;
    double switch_penalty = 4.0;  // Viterbi: cost (nats) of entering/leaving a segment
    double enter = 0.6;           // hysteresis: probability needed to start a segment
    double exit = 0.4;            // hysteresis: probability below which a segment ends
};

struct SegmentOptions {
    double min_duration_sec = 2.0;
    double merge_gap_sec = 3.0;
    bool snap_to_shots = true;
    double snap_tolerance_sec = 1.5;
};

struct VerificationOptions {
    bool enabled = true;
    int frames_per_segment = 6;
    int max_segments = 40;
    int image_max_side = 448;
    bool refine_bounds = true;
    std::string prompt_file = "prompts/verify.en.txt";
};

// One analysis depth ("describe everything" mode).
struct DepthOptions {
    bool use_shots = true;        // windows follow shot cuts (split when longer than max_window_sec)
    double max_window_sec = 15;   // longest segment described at once
    double min_window_sec = 1.0;  // shorter windows are merged into their neighbour
    int frames = 3;               // frames shown to the vision-language model per window
};

struct AnalysisOptions {
    std::string vocabulary_file = "vocabulary/tags.en.json";
    double tag_threshold = 0.6;         // probability a tag must reach
    double tag_min_duration_sec = 1.5;
    int tag_top_k = 5;                  // a tag must rank among the k best vocabulary entries of a frame
    std::string describe_prompt_file = "prompts/describe.en.txt";
    std::string speech_language = "auto";
    // Segments described at once by the vision-language model: 0 = automatic (by memory,
    // and 1 in exact mode), otherwise an upper bound (1 = one at a time).
    int parallel_scenes = 0;
    DepthOptions quick{false, 10.0, 1.0, 1};
    DepthOptions standard{true, 15.0, 1.0, 3};
    DepthOptions deep{true, 6.0, 1.0, 5};

    const DepthOptions& depth(const std::string& name) const;
};

// How deeply a still image is analysed.
struct ImageDepthOptions {
    bool objects = true;        // locate objects (boxes) and mask them
    int image_max_side = 896;   // size sent to the vision-language model
    int max_objects = 40;
};

struct ImageOptions {
    std::string prompt_file = "prompts/describe_image.en.txt";
    std::string locate_prompt_file = "prompts/locate_objects.en.txt";
    int decode_max_side = 1600;  // working copy of the image
    int mask_max_side = 1024;    // masks are stored at this size (long side)
    ImageDepthOptions quick{false, 672, 0};
    ImageDepthOptions standard{true, 896, 40};
    ImageDepthOptions deep{true, 1120, 60};

    const ImageDepthOptions& depth(const std::string& name) const;
};

// Algorithm parameters of the cascade. Defaults here mirror config/pipeline.defaults.json
// (a unit test keeps the two in sync).
struct PipelineConfig {
    IndexingOptions indexing;
    ScoringOptions scoring;
    SmoothingOptions smoothing;
    SegmentOptions segments;
    VerificationOptions verification;
    AnalysisOptions analysis;
    ImageOptions images;

    static PipelineConfig from_json(const Json& j);
    Json to_json() const;
};

}  // namespace emai
