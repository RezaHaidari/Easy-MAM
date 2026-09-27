#pragma once

#include <array>
#include <cstdint>
#include <vector>

namespace emai {

// Tightly packed 8-bit RGB image (row stride = width * 3).
struct ImageRGB8 {
    int width = 0;
    int height = 0;
    std::vector<uint8_t> pixels;

    ImageRGB8() = default;
    ImageRGB8(int w, int h) : width(w), height(h), pixels(static_cast<size_t>(w) * h * 3, 0) {}

    bool empty() const { return width <= 0 || height <= 0; }
    uint8_t* at(int x, int y) { return pixels.data() + (static_cast<size_t>(y) * width + x) * 3; }
    const uint8_t* at(int x, int y) const { return pixels.data() + (static_cast<size_t>(y) * width + x) * 3; }
};

// Antialiased bilinear (triangle filter) resampling, equivalent to PIL's
// Image.resize(..., BILINEAR) used by most Hugging Face image processors.
ImageRGB8 resize(const ImageRGB8& src, int width, int height);

// Scale so the longest side is at most max_side (never upscales).
ImageRGB8 fit_within(const ImageRGB8& src, int max_side);

// Scale so the shortest side equals `side`, then crop the center side x side square.
ImageRGB8 resize_shortest_center_crop(const ImageRGB8& src, int side);

ImageRGB8 crop(const ImageRGB8& src, int x, int y, int width, int height);

// Compute output size that fits within max_side keeping aspect ratio (even sizes).
std::array<int, 2> fit_size(int width, int height, int max_side);

// Write planar CHW float tensor data: (pixel / 255 - mean) / std.
void to_chw_normalized(const ImageRGB8& img, const std::array<float, 3>& mean, const std::array<float, 3>& std,
                       float* out);

}  // namespace emai

namespace emai {

// Rotate clockwise by 90 * turns degrees (used for phone videos with a display matrix).
ImageRGB8 rotate_quarter_turns(const ImageRGB8& src, int turns);

}  // namespace emai
