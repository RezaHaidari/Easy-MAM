#include "temporal/smoothing.h"

#include <algorithm>
#include <array>
#include <cmath>

namespace emai {

int window_frames(double window_sec, double fps) {
    int n = static_cast<int>(std::lround(window_sec * fps));
    if (n < 1) n = 1;
    if (n % 2 == 0) ++n;
    return n;
}

std::vector<float> median_filter(std::span<const float> x, int window) {
    const int n = static_cast<int>(x.size());
    const int half = std::max(0, window / 2);
    std::vector<float> out(x.size());
    std::vector<float> buf;
    for (int i = 0; i < n; ++i) {
        const int r = std::min({half, i, n - 1 - i});
        buf.assign(x.begin() + (i - r), x.begin() + (i + r + 1));
        std::nth_element(buf.begin(), buf.begin() + r, buf.end());
        out[static_cast<size_t>(i)] = buf[static_cast<size_t>(r)];
    }
    return out;
}

std::vector<float> mean_filter(std::span<const float> x, int window) {
    const int n = static_cast<int>(x.size());
    const int half = std::max(0, window / 2);
    std::vector<double> prefix(x.size() + 1, 0.0);
    for (int i = 0; i < n; ++i) prefix[static_cast<size_t>(i) + 1] = prefix[static_cast<size_t>(i)] + x[static_cast<size_t>(i)];
    std::vector<float> out(x.size());
    for (int i = 0; i < n; ++i) {
        const int r = std::min({half, i, n - 1 - i});
        const double sum = prefix[static_cast<size_t>(i + r + 1)] - prefix[static_cast<size_t>(i - r)];
        out[static_cast<size_t>(i)] = static_cast<float>(sum / (2 * r + 1));
    }
    return out;
}

std::vector<float> smooth(std::span<const float> x, SmoothingFilter filter, int window) {
    switch (filter) {
        case SmoothingFilter::Median: return median_filter(x, window);
        case SmoothingFilter::Mean: return mean_filter(x, window);
        case SmoothingFilter::None: break;
    }
    return {x.begin(), x.end()};
}

std::vector<uint8_t> threshold_mask(std::span<const float> p, float threshold) {
    std::vector<uint8_t> m(p.size());
    for (size_t i = 0; i < p.size(); ++i) m[i] = p[i] >= threshold ? 1 : 0;
    return m;
}

std::vector<uint8_t> hysteresis_mask(std::span<const float> p, float enter, float exit) {
    std::vector<uint8_t> m(p.size(), 0);
    size_t i = 0;
    while (i < p.size()) {
        if (p[i] < exit) {
            ++i;
            continue;
        }
        size_t j = i;
        bool strong = false;
        while (j < p.size() && p[j] >= exit) {
            strong = strong || p[j] >= enter;
            ++j;
        }
        if (strong) std::fill(m.begin() + static_cast<std::ptrdiff_t>(i), m.begin() + static_cast<std::ptrdiff_t>(j), 1);
        i = j;
    }
    return m;
}

std::vector<uint8_t> viterbi_mask(std::span<const float> p, float threshold, float switch_penalty) {
    const size_t n = p.size();
    std::vector<uint8_t> mask(n, 0);
    if (n == 0) return mask;
    constexpr float eps = 1e-6f;
    const float log_t1 = std::log(std::clamp(threshold, eps, 1.0f - eps));
    const float log_t0 = std::log(1.0f - std::clamp(threshold, eps, 1.0f - eps));
    auto emit = [&](size_t t, int state) {
        const float q = std::clamp(p[t], eps, 1.0f - eps);
        return state == 1 ? std::log(q) - log_t1 : std::log(1.0f - q) - log_t0;
    };

    // back[t][s] = previous state that led to state s at time t
    std::vector<std::array<uint8_t, 2>> back(n);
    float v0 = emit(0, 0);
    float v1 = emit(0, 1);
    for (size_t t = 1; t < n; ++t) {
        const float stay0 = v0, from1to0 = v1 - switch_penalty;
        const float stay1 = v1, from0to1 = v0 - switch_penalty;
        float n0, n1;
        if (stay0 >= from1to0) {
            n0 = stay0;
            back[t][0] = 0;
        } else {
            n0 = from1to0;
            back[t][0] = 1;
        }
        if (stay1 >= from0to1) {
            n1 = stay1;
            back[t][1] = 1;
        } else {
            n1 = from0to1;
            back[t][1] = 0;
        }
        v0 = n0 + emit(t, 0);
        v1 = n1 + emit(t, 1);
    }
    uint8_t s = v1 > v0 ? 1 : 0;
    for (size_t t = n; t-- > 0;) {
        mask[t] = s;
        if (t > 0) s = back[t][s];
    }
    return mask;
}

std::vector<uint8_t> decide(std::span<const float> p, const SmoothingOptions& o) {
    switch (o.method) {
        case DecisionMethod::Threshold: return threshold_mask(p, static_cast<float>(o.threshold));
        case DecisionMethod::Hysteresis: return hysteresis_mask(p, static_cast<float>(o.enter), static_cast<float>(o.exit));
        case DecisionMethod::Viterbi:
            return viterbi_mask(p, static_cast<float>(o.threshold), static_cast<float>(o.switch_penalty));
    }
    return threshold_mask(p, static_cast<float>(o.threshold));
}

}  // namespace emai
