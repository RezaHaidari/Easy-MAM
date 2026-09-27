#include "shots/histogram_shot_detector.h"

#include <algorithm>
#include <cmath>

namespace emai {

HistogramShotDetector::Options HistogramShotDetector::Options::from_json(const Json& j) {
    Options o;
    warn_unknown_keys(j, {"fps", "threshold", "min_shot_sec", "max_side"}, "histogram shot detector");
    o.fps = std::clamp(get_or(j, "fps", o.fps), 0.5, 30.0);
    o.threshold = get_or(j, "threshold", o.threshold);
    o.min_shot_sec = get_or(j, "min_shot_sec", o.min_shot_sec);
    o.max_side = std::max(16, get_or(j, "max_side", o.max_side));
    return o;
}

StreamSpec HistogramShotDetector::input_spec() const {
    StreamSpec s;
    s.fps = options_.fps;
    s.max_side = options_.max_side;
    return s;
}

void HistogramShotDetector::begin(const VideoInfo&) {
    has_prev_ = false;
    last_cut_ = 0.0;
    cuts_.clear();
}

HistogramShotDetector::Histogram HistogramShotDetector::histogram(const ImageRGB8& image) {
    Histogram h{};
    const size_t n = static_cast<size_t>(image.width) * image.height;
    for (size_t i = 0; i < n; ++i) {
        const float r = image.pixels[i * 3] / 255.0f;
        const float g = image.pixels[i * 3 + 1] / 255.0f;
        const float b = image.pixels[i * 3 + 2] / 255.0f;
        const float mx = std::max({r, g, b});
        const float mn = std::min({r, g, b});
        const float d = mx - mn;
        float hue = 0.0f;
        if (d > 1e-6f) {
            if (mx == r) {
                hue = std::fmod((g - b) / d, 6.0f);
            } else if (mx == g) {
                hue = (b - r) / d + 2.0f;
            } else {
                hue = (r - g) / d + 4.0f;
            }
            hue /= 6.0f;
            if (hue < 0) hue += 1.0f;
        }
        const float sat = mx > 1e-6f ? d / mx : 0.0f;
        const int hb = std::min(15, static_cast<int>(hue * 16));
        const int sb = std::min(3, static_cast<int>(sat * 4));
        const int vb = std::min(3, static_cast<int>(mx * 4));
        h[static_cast<size_t>(hb * 16 + sb * 4 + vb)] += 1.0f;
    }
    if (n > 0) {
        for (float& v : h) v /= static_cast<float>(n);
    }
    return h;
}

float HistogramShotDetector::distance(const Histogram& a, const Histogram& b) {
    float s = 0.0f;
    for (size_t i = 0; i < a.size(); ++i) s += std::abs(a[i] - b[i]);
    return 0.5f * s;
}

void HistogramShotDetector::push(const Frame& frame) {
    const Histogram h = histogram(frame.image);
    if (has_prev_) {
        const float d = distance(prev_, h);
        if (d >= options_.threshold && frame.time_sec - last_cut_ >= options_.min_shot_sec) {
            cuts_.push_back(frame.time_sec);
            last_cut_ = frame.time_sec;
        }
    }
    prev_ = h;
    has_prev_ = true;
}

std::vector<double> HistogramShotDetector::finish() { return cuts_; }

}  // namespace emai
