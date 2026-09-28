#include "decode/image_decode.h"

#include <algorithm>
#include <cstring>
#include <fstream>

#include "common/cancel.h"
#include "common/error.h"
#include "registry/registry.h"

namespace emai {
namespace {

uint16_t read16(const uint8_t* p, bool big) { return big ? static_cast<uint16_t>(p[0] << 8 | p[1]) : static_cast<uint16_t>(p[1] << 8 | p[0]); }

uint32_t read32(const uint8_t* p, bool big) {
    return big ? (uint32_t{p[0]} << 24 | uint32_t{p[1]} << 16 | uint32_t{p[2]} << 8 | p[3])
               : (uint32_t{p[3]} << 24 | uint32_t{p[2]} << 16 | uint32_t{p[1]} << 8 | p[0]);
}

// Orientation tag (0x0112) of IFD0 in a TIFF structure starting at `tiff`.
int tiff_orientation(const uint8_t* tiff, size_t size) {
    if (size < 8) return 1;
    const bool big = tiff[0] == 'M' && tiff[1] == 'M';
    if (!big && !(tiff[0] == 'I' && tiff[1] == 'I')) return 1;
    const uint32_t ifd = read32(tiff + 4, big);
    if (ifd + 2 > size) return 1;
    const uint16_t count = read16(tiff + ifd, big);
    for (uint16_t i = 0; i < count; ++i) {
        const size_t e = ifd + 2 + static_cast<size_t>(i) * 12;
        if (e + 12 > size) break;
        if (read16(tiff + e, big) == 0x0112) {
            const int v = read16(tiff + e + 8, big);
            return v >= 1 && v <= 8 ? v : 1;
        }
    }
    return 1;
}

ImageRGB8 flip_horizontal(const ImageRGB8& src) {
    ImageRGB8 out(src.width, src.height);
    for (int y = 0; y < src.height; ++y) {
        for (int x = 0; x < src.width; ++x) std::memcpy(out.at(src.width - 1 - x, y), src.at(x, y), 3);
    }
    return out;
}

}  // namespace

int exif_orientation(const fs::path& file) {
    std::ifstream in(file, std::ios::binary);
    if (!in) return 1;
    std::vector<uint8_t> head(256 * 1024);
    in.read(reinterpret_cast<char*>(head.data()), static_cast<std::streamsize>(head.size()));
    head.resize(static_cast<size_t>(in.gcount()));
    if (head.size() >= 4 && ((head[0] == 'I' && head[1] == 'I') || (head[0] == 'M' && head[1] == 'M'))) {
        return tiff_orientation(head.data(), head.size());  // TIFF file
    }
    if (head.size() < 4 || head[0] != 0xFF || head[1] != 0xD8) return 1;  // not a JPEG
    size_t pos = 2;
    while (pos + 4 <= head.size() && head[pos] == 0xFF) {
        const uint8_t marker = head[pos + 1];
        const size_t len = static_cast<size_t>(head[pos + 2]) << 8 | head[pos + 3];
        if (marker == 0xDA || len < 2) break;  // start of scan: no EXIF before the image data
        if (marker == 0xE1 && pos + 4 + len - 2 <= head.size() && len > 8 &&
            std::memcmp(head.data() + pos + 4, "Exif\0\0", 6) == 0) {
            return tiff_orientation(head.data() + pos + 10, len - 8);
        }
        pos += 2 + len;
    }
    return 1;
}

ImageRGB8 apply_exif_orientation(const ImageRGB8& image, int orientation) {
    switch (orientation) {
        case 2: return flip_horizontal(image);
        case 3: return rotate_quarter_turns(image, 2);
        case 4: return flip_horizontal(rotate_quarter_turns(image, 2));
        case 5: return flip_horizontal(rotate_quarter_turns(image, 1));
        case 6: return rotate_quarter_turns(image, 1);
        case 7: return flip_horizontal(rotate_quarter_turns(image, 3));
        case 8: return rotate_quarter_turns(image, 3);
        default: return image;
    }
}

ImageRGB8 decode_image(const BackendRegistry& registry, const IndexingOptions& options, const fs::path& file,
                       int max_side, VideoInfo& info) {
    auto source = registry.create_frame_source(options);
    info = source->open(file);
    CancelToken never;
    auto frames = source->grab({0.0}, max_side, never);
    if (frames.empty()) throw Error(ErrorCode::Decode, "could not decode the image " + path_to_utf8(file.filename()));
    const int orientation = exif_orientation(file);
    ImageRGB8 image = apply_exif_orientation(frames[0].image, orientation);
    if (orientation >= 5) std::swap(info.width, info.height);
    info.is_image = true;
    info.duration_sec = 0;
    info.fps = 0;
    info.frame_count = 1;
    info.has_audio = false;
    return image;
}

}  // namespace emai
