#pragma once

#include <string>

#include "common/fs.h"

namespace emai {

// Stable content fingerprint of a video file: FNV-1a 64 over the file size and
// its first and last megabyte. Survives renames/moves, cheap for huge files.
std::string video_fingerprint(const fs::path& path);

// Short stable hash of arbitrary text (used to key caches by parameters).
std::string short_hash(std::string_view text);

}  // namespace emai
