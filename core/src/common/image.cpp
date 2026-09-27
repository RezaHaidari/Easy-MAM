#include "common/image.h"

#include <algorithm>
#include <cmath>

namespace emai {
namespace {

struct Contribution {
    int first = 0;
    std::vector<float> weights;
};

// Precompute 1-D filter taps for resampling `in_size` -> `out_size`.
std::vector<Contribution> compute_taps(int in_size, int out_size) {
    const double scale = static_cast<double>(in_size) / out_size;
    const double filter_scale = std::max(1.0, scale);
    const double support = 1.0 * filter_scale;  // triangle filter has support 1
    std::vector<Contribution> taps(static_cast<size_t>(out_size));
    for (int i = 0; i < out_size; ++i) {
        const double center = (i + 0.5) * scale;
        const int x0 = std::max(0, static_cast<int>(std::floor(center - support + 0.5)));
        const int x1 = std::min(in_size, static_cast<int>(std::floor(center + support + 0.5)));
        Contribution& c = taps[static_cast<size_t>(i)];
        c.first = x0;
        double total = 0.0;
        for (int x = x0; x < x1; ++x) {
            const double d = (x - center + 0.5) / filter_scale;
            const double w = std::max(0.0, 1.0 - std::abs(d));
            c.weights.push_back(static_cast<float>(w));
            total += w;
        }
        if (total > 0.0) {
            for (float& w : c.weights) w = static_cast<float>(w / total);
        }
    }
    return taps;
}

uint8_t clamp_u8(float v) { return static_cast<uint8_t>(std::clamp(std::lround(v), 0L, 255L)); }

}  // namespace

ImageRGB8 resize(const ImageRGB8& src, int width, int height) {
    if (src.empty() || width <= 0 || height <= 0) return {};
    if (src.width == width && src.height == height) return src;

    // Horizontal pass: src (W x H) -> tmp (width x H), kept in float.
    const auto htaps = compute_taps(src.width, width);
    std::vector<float> tmp(static_cast<size_t>(width) * src.height * 3);
    for (int y = 0; y < src.height; ++y) {
        const uint8_t* row = src.at(0, y);
        float* out = tmp.data() + static_cast<size_t>(y) * width * 3;
        for (int x = 0; x < width; ++x) {
            const Contribution& c = htaps[static_cast<size_t>(x)];
            float r = 0, g = 0, b = 0;
            for (size_t k = 0; k < c.weights.size(); ++k) {
                const uint8_t* p = row + (c.first + static_cast<int>(k)) * 3;
                r += p[0] * c.weights[k];
                g += p[1] * c.weights[k];
                b += p[2] * c.weights[k];
            }
            out[x * 3 + 0] = r;
            out[x * 3 + 1] = g;
            out[x * 3 + 2] = b;
        }
    }

    // Vertical pass: tmp (width x H) -> dst (width x height).
    const auto vtaps = compute_taps(src.height, height);
    ImageRGB8 dst(width, height);
    for (int y = 0; y < height; ++y) {
        const Contribution& c = vtaps[static_cast<size_t>(y)];
        uint8_t* out = dst.at(0, y);
        for (int x = 0; x < width; ++x) {
            float r = 0, g = 0, b = 0;
            for (size_t k = 0; k < c.weights.size(); ++k) {
                const float* p = tmp.data() + (static_cast<size_t>(c.first + static_cast<int>(k)) * width + x) * 3;
                r += p[0] * c.weights[k];
                g += p[1] * c.weights[k];
                b += p[2] * c.weights[k];
            }
            out[x * 3 + 0] = clamp_u8(r);
            out[x * 3 + 1] = clamp_u8(g);
            out[x * 3 + 2] = clamp_u8(b);
        }
    }
    return dst;
}

std::array<int, 2> fit_size(int width, int height, int max_side) {
    if (width <= 0 || height <= 0) return {0, 0};
    const int longest = std::max(width, height);
    if (max_side <= 0 || longest <= max_side) return {width, height};
    const double s = static_cast<double>(max_side) / longest;
    int w = std::max(2, static_cast<int>(std::lround(width * s)));
    int h = std::max(2, static_cast<int>(std::lround(height * s)));
    w -= w % 2;
    h -= h % 2;
    return {w, h};
}

ImageRGB8 fit_within(const ImageRGB8& src, int max_side) {
    const auto [w, h] = fit_size(src.width, src.height, max_side);
    return resize(src, w, h);
}

ImageRGB8 crop(const ImageRGB8& src, int x, int y, int width, int height) {
    x = std::clamp(x, 0, std::max(0, src.width - 1));
    y = std::clamp(y, 0, std::max(0, src.height - 1));
    width = std::clamp(width, 0, src.width - x);
    height = std::clamp(height, 0, src.height - y);
    ImageRGB8 dst(width, height);
    for (int row = 0; row < height; ++row) {
        std::copy_n(src.at(x, y + row), static_cast<size_t>(width) * 3, dst.at(0, row));
    }
    return dst;
}

ImageRGB8 resize_shortest_center_crop(const ImageRGB8& src, int side) {
    if (src.empty() || side <= 0) return {};
    const double s = static_cast<double>(side) / std::min(src.width, src.height);
    const int w = std::max(side, static_cast<int>(std::lround(src.width * s)));
    const int h = std::max(side, static_cast<int>(std::lround(src.height * s)));
    const ImageRGB8 scaled = resize(src, w, h);
    return crop(scaled, (w - side) / 2, (h - side) / 2, side, side);
}

void to_chw_normalized(const ImageRGB8& img, const std::array<float, 3>& mean, const std::array<float, 3>& std,
                       float* out) {
    const size_t plane = static_cast<size_t>(img.width) * img.height;
    for (int c = 0; c < 3; ++c) {
        const float m = mean[static_cast<size_t>(c)];
        const float inv = 1.0f / std[static_cast<size_t>(c)];
        float* dst = out + plane * static_cast<size_t>(c);
        for (size_t i = 0; i < plane; ++i) {
            dst[i] = (img.pixels[i * 3 + static_cast<size_t>(c)] / 255.0f - m) * inv;
        }
    }
}

}  // namespace emai

namespace emai {

ImageRGB8 rotate_quarter_turns(const ImageRGB8& src, int turns) {
    turns = ((turns % 4) + 4) % 4;
    if (turns == 0 || src.empty()) return src;
    const bool swap = turns % 2 == 1;
    ImageRGB8 dst(swap ? src.height : src.width, swap ? src.width : src.height);
    for (int y = 0; y < src.height; ++y) {
        for (int x = 0; x < src.width; ++x) {
            int nx = x, ny = y;
            switch (turns) {
                case 1: nx = src.height - 1 - y; ny = x; break;
                case 2: nx = src.width - 1 - x; ny = src.height - 1 - y; break;
                case 3: nx = y; ny = src.width - 1 - x; break;
                default: break;
            }
            const uint8_t* s = src.at(x, y);
            uint8_t* d = dst.at(nx, ny);
            d[0] = s[0];
            d[1] = s[1];
            d[2] = s[2];
        }
    }
    return dst;
}

}  // namespace emai
