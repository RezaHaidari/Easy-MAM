#pragma once

#include <algorithm>
#include <cstdint>
#include <string>
#include <vector>

#include "common/cancel.h"
#include "common/image.h"
#include "config/json_util.h"

namespace emai {

// Axis-aligned box in normalized image coordinates (0..1).
struct Box {
    float x0 = 0, y0 = 0, x1 = 0, y1 = 0;

    float area() const { return std::max(0.0f, x1 - x0) * std::max(0.0f, y1 - y0); }
    Json to_json() const;
    static Box from_json(const Json& j);
};

float iou(const Box& a, const Box& b);

// Binary mask as run lengths over the row-major pixels, starting with a run of 0s
// (so [3, 2, 5] = 3 off, 2 on, 5 off). Stored at a reduced size; scale to draw.
struct ObjectMask {
    int width = 0;
    int height = 0;
    std::vector<uint32_t> rle;
    float score = 0;  // predicted mask quality (0..1)

    Json to_json() const;
    static ObjectMask from_json(const Json& j);
    // Fraction of pixels that are on.
    double coverage() const;
};

std::vector<uint32_t> rle_encode(const std::vector<uint8_t>& bits);
std::vector<uint8_t> rle_decode(const std::vector<uint32_t>& rle, size_t size);

// Cuts the exact outline of objects given their boxes (SAM-style promptable segmentation).
class ISegmenter {
public:
    virtual ~ISegmenter() = default;
    virtual std::string id() const = 0;
    // One mask per box (same order); an empty mask when nothing was found. Masks fit
    // within `max_side` keeping the image's aspect ratio.
    virtual std::vector<ObjectMask> segment(const ImageRGB8& image, const std::vector<Box>& boxes, int max_side,
                                            const CancelToken& cancel) = 0;
    virtual bool release_buffers() { return false; }
};

}  // namespace emai
