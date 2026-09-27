#include "temporal/segments.h"

#include <algorithm>
#include <cmath>

#include "temporal/smoothing.h"

namespace emai {
namespace {

double median_step(std::span<const double> times) {
    if (times.size() < 2) return 1.0;
    std::vector<double> d;
    d.reserve(times.size() - 1);
    for (size_t i = 1; i < times.size(); ++i) d.push_back(times[i] - times[i - 1]);
    std::nth_element(d.begin(), d.begin() + static_cast<std::ptrdiff_t>(d.size() / 2), d.end());
    return std::max(1e-3, d[d.size() / 2]);
}

}  // namespace

std::vector<Segment> mask_to_segments(std::span<const uint8_t> mask, std::span<const double> times, double duration) {
    std::vector<Segment> out;
    const size_t n = std::min(mask.size(), times.size());
    const double step = median_step(times.subspan(0, n));
    auto sample_end = [&](size_t i) {
        const double e = i + 1 < n ? times[i + 1] : times[i] + step;
        return duration > 0 ? std::min(e, duration) : e;
    };
    size_t i = 0;
    while (i < n) {
        if (!mask[i]) {
            ++i;
            continue;
        }
        size_t j = i;
        while (j + 1 < n && mask[j + 1]) ++j;
        out.push_back({times[i], sample_end(j), 0.0f, 0.0f});
        i = j + 1;
    }
    return out;
}

std::vector<Segment> merge_gaps(std::vector<Segment> segments, double max_gap) {
    if (segments.empty()) return segments;
    std::sort(segments.begin(), segments.end(), [](const Segment& a, const Segment& b) { return a.start < b.start; });
    std::vector<Segment> out;
    out.push_back(segments.front());
    for (size_t i = 1; i < segments.size(); ++i) {
        Segment& last = out.back();
        if (segments[i].start - last.end <= max_gap) {
            last.end = std::max(last.end, segments[i].end);
            last.peak = std::max(last.peak, segments[i].peak);
        } else {
            out.push_back(segments[i]);
        }
    }
    return out;
}

std::vector<Segment> drop_short(std::vector<Segment> segments, double min_duration) {
    std::erase_if(segments, [&](const Segment& s) { return s.duration() + 1e-9 < min_duration; });
    return segments;
}

std::vector<Segment> snap_to_cuts(std::vector<Segment> segments, std::span<const double> cuts, double duration,
                                  double tolerance) {
    std::vector<double> anchors(cuts.begin(), cuts.end());
    anchors.push_back(0.0);
    if (duration > 0) anchors.push_back(duration);
    std::sort(anchors.begin(), anchors.end());

    auto nearest = [&](double t) {
        double best = t;
        double best_d = tolerance;
        for (double a : anchors) {
            const double d = std::abs(a - t);
            if (d <= best_d) {
                best_d = d;
                best = a;
            }
        }
        return best;
    };
    for (Segment& s : segments) {
        const double ns = nearest(s.start);
        const double ne = nearest(s.end);
        if (ne - ns > 1e-6) {
            s.start = ns;
            s.end = ne;
        }
    }
    return merge_gaps(std::move(segments), 0.0);
}

void score_segments(std::vector<Segment>& segments, std::span<const double> times, std::span<const float> probs) {
    const size_t n = std::min(times.size(), probs.size());
    for (Segment& s : segments) {
        double sum = 0.0;
        float peak = 0.0f;
        int count = 0;
        for (size_t i = 0; i < n; ++i) {
            if (times[i] + 1e-9 >= s.start && times[i] < s.end) {
                sum += probs[i];
                peak = std::max(peak, probs[i]);
                ++count;
            }
        }
        if (count > 0) {
            s.confidence = static_cast<float>(sum / count);
            s.peak = peak;
        }
    }
}

SegmentationResult segment_scores(std::span<const float> probs, std::span<const double> times, double duration,
                                  double sample_fps, std::span<const double> cuts, const SmoothingOptions& smoothing,
                                  const SegmentOptions& options) {
    SegmentationResult r;
    r.smoothed = smooth(probs, smoothing.filter, window_frames(smoothing.window_sec, sample_fps));
    const std::vector<uint8_t> mask = decide(r.smoothed, smoothing);
    std::vector<Segment> segs = mask_to_segments(mask, times, duration);
    segs = merge_gaps(std::move(segs), options.merge_gap_sec);
    if (options.snap_to_shots) segs = snap_to_cuts(std::move(segs), cuts, duration, options.snap_tolerance_sec);
    segs = drop_short(std::move(segs), options.min_duration_sec);
    score_segments(segs, times, r.smoothed);
    r.segments = std::move(segs);
    return r;
}

double temporal_iou(double a_start, double a_end, double b_start, double b_end) {
    const double inter = std::max(0.0, std::min(a_end, b_end) - std::max(a_start, b_start));
    const double uni = std::max(a_end, b_end) - std::min(a_start, b_start);
    return uni > 0 ? inter / uni : 0.0;
}

}  // namespace emai
