#include "analysis/analysis_windows.h"

#include <algorithm>
#include <cmath>

namespace emai {

std::vector<TimeWindow> plan_windows(double duration, std::span<const double> cuts, const DepthOptions& depth) {
    std::vector<TimeWindow> out;
    if (duration <= 0) return out;
    const double max_len = depth.max_window_sec > 0 ? depth.max_window_sec : duration;

    std::vector<double> bounds{0.0};
    if (depth.use_shots) {
        for (double c : cuts) {
            if (c > bounds.back() + 1e-6 && c < duration - 1e-6) bounds.push_back(c);
        }
    }
    bounds.push_back(duration);

    std::vector<TimeWindow> raw;
    for (size_t i = 0; i + 1 < bounds.size(); ++i) {
        const double a = bounds[i], b = bounds[i + 1];
        const int parts = std::max(1, static_cast<int>(std::ceil((b - a) / max_len - 1e-9)));
        for (int k = 0; k < parts; ++k) raw.push_back({a + (b - a) * k / parts, a + (b - a) * (k + 1) / parts});
    }
    // Merge short windows into the previous one (or the next when first).
    for (const TimeWindow& w : raw) {
        if (!out.empty() && (w.end - w.start < depth.min_window_sec ||
                             out.back().end - out.back().start < depth.min_window_sec)) {
            out.back().end = w.end;
        } else {
            out.push_back(w);
        }
    }
    return out;
}

std::vector<double> spread_times(double start, double end, int n) {
    n = std::max(1, n);
    const double dur = std::max(0.0, end - start);
    std::vector<double> t;
    t.reserve(static_cast<size_t>(n));
    for (int k = 0; k < n; ++k) t.push_back(start + (k + 0.5) * dur / n);
    return t;
}

}  // namespace emai
