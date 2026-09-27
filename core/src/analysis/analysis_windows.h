#pragma once

#include <span>
#include <vector>

#include "config/pipeline_config.h"

namespace emai {

struct TimeWindow {
    double start = 0;
    double end = 0;
};

// Split a video into the windows that are described one at a time: shot
// boundaries when `depth.use_shots`, otherwise fixed-length chunks; windows
// longer than max_window_sec are split evenly, shorter than min_window_sec merged.
std::vector<TimeWindow> plan_windows(double duration, std::span<const double> cuts, const DepthOptions& depth);

// `n` timestamps evenly spread inside [start, end) (centres of n equal parts).
std::vector<double> spread_times(double start, double end, int n);

}  // namespace emai
