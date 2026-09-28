#pragma once

#include "common/fs.h"
#include "common/image.h"
#include "decode/frame_source.h"

namespace emai {

class BackendRegistry;
struct IndexingOptions;

// EXIF orientation of a JPEG/TIFF-style file (1..8; 1 = as stored, also when unknown).
int exif_orientation(const fs::path& file);

// Turns and mirrors an image so that it looks as the EXIF orientation says.
ImageRGB8 apply_exif_orientation(const ImageRGB8& image, int orientation);

// Decodes a still image (the first frame for animated formats) upright, fitting
// within `max_side`. `info` receives the upright size and is marked as an image.
ImageRGB8 decode_image(const BackendRegistry& registry, const IndexingOptions& options, const fs::path& file,
                       int max_side, VideoInfo& info);

}  // namespace emai
