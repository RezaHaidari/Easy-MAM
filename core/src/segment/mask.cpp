#include "segment/segmenter.h"

#include <algorithm>

namespace emai {

Json Box::to_json() const { return Json::array({x0, y0, x1, y1}); }

Box Box::from_json(const Json& j) {
    Box b;
    if (j.is_array() && j.size() == 4) {
        b.x0 = j[0].get<float>();
        b.y0 = j[1].get<float>();
        b.x1 = j[2].get<float>();
        b.y1 = j[3].get<float>();
    }
    return b;
}

float iou(const Box& a, const Box& b) {
    const Box i{std::max(a.x0, b.x0), std::max(a.y0, b.y0), std::min(a.x1, b.x1), std::min(a.y1, b.y1)};
    const float inter = i.area();
    const float uni = a.area() + b.area() - inter;
    return uni > 0 ? inter / uni : 0.0f;
}

std::vector<uint32_t> rle_encode(const std::vector<uint8_t>& bits) {
    std::vector<uint32_t> out;
    uint8_t current = 0;
    uint32_t run = 0;
    for (uint8_t b : bits) {
        const uint8_t v = b ? 1 : 0;
        if (v != current) {
            out.push_back(run);
            run = 0;
            current = v;
        }
        ++run;
    }
    out.push_back(run);
    return out;
}

std::vector<uint8_t> rle_decode(const std::vector<uint32_t>& rle, size_t size) {
    std::vector<uint8_t> out(size, 0);
    size_t pos = 0;
    uint8_t v = 0;
    for (uint32_t run : rle) {
        const size_t end = std::min(size, pos + run);
        if (v) std::fill(out.begin() + static_cast<std::ptrdiff_t>(pos), out.begin() + static_cast<std::ptrdiff_t>(end), 1);
        pos = end;
        v ^= 1;
    }
    return out;
}

Json ObjectMask::to_json() const {
    return Json{{"width", width}, {"height", height}, {"rle", rle}, {"score", score}};
}

ObjectMask ObjectMask::from_json(const Json& j) {
    ObjectMask m;
    m.width = get_or(j, "width", 0);
    m.height = get_or(j, "height", 0);
    m.rle = get_or<std::vector<uint32_t>>(j, "rle", {});
    m.score = get_or(j, "score", 0.0f);
    return m;
}

double ObjectMask::coverage() const {
    const double total = static_cast<double>(width) * height;
    if (total <= 0) return 0;
    double on = 0;
    for (size_t i = 1; i < rle.size(); i += 2) on += rle[i];
    return on / total;
}

}  // namespace emai
