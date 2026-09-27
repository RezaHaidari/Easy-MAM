#pragma once

#include <cstdint>
#include <span>
#include <vector>

#include "config/pipeline_config.h"

namespace emai {

struct Segment {
    double start = 0;
    double end = 0;
    float confidence = 0;  // mean (smoothed) probability inside the segment
    float peak = 0;        // max probability inside the segment

    double duration() const { return end - start; }
};

// Each sample i covers [times[i], times[i+1]); the last one covers one median step,
// clamped to `duration`.
std::vector<Segment> mask_to_segments(std::span<const uint8_t> mask, std::span<const double> times, double duration);

// Merge segments separated by gaps <= max_gap (also merges overlaps). Input must be sorted.
std::vector<Segment> merge_gaps(std::vector<Segment> segments, double max_gap);

std::vector<Segment> drop_short(std::vector<Segment> segments, double min_duration);

// Move each start/end to the nearest shot cut (or video start/end) within `tolerance`.
std::vector<Segment> snap_to_cuts(std::vector<Segment> segments, std::span<const double> cuts, double duration,
                                  double tolerance);

// Recompute confidence/peak from per-sample probabilities.
void score_segments(std::vector<Segment>& segments, std::span<const double> times, std::span<const float> probs);

// Full post-processing chain: smoothing -> decision -> segments -> merge -> snap -> drop short -> score.
struct SegmentationResult {
    std::vector<float> smoothed;
    std::vector<Segment> segments;
};
SegmentationResult segment_scores(std::span<const float> probs, std::span<const double> times, double duration,
                                  double sample_fps, std::span<const double> cuts, const SmoothingOptions& smoothing,
                                  const SegmentOptions& options);

// Intersection over union of two time intervals.
double temporal_iou(double a_start, double a_end, double b_start, double b_end);

}  // namespace emai
