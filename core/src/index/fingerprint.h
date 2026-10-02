#pragma once

#include <string>

#include "common/fs.h"
#include "config/json_util.h"

namespace emai {

// Stable content fingerprint of a video file: FNV-1a 64 over the file size and
// its first and last megabyte. Survives renames/moves, cheap for huge files.
std::string video_fingerprint(const fs::path& path);

// The cache key of a request's media: its "key" when given (the caller already knows the
// file's fingerprint, or the media has no file of its own, e.g. a Photos asset), else the
// fingerprint of `path`. A key must be 1-64 characters of [A-Za-z0-9._-].
std::string media_key(const Json& request, const fs::path& path);
bool valid_media_key(std::string_view key);

// Short stable hash of arbitrary text (used to key caches by parameters).
std::string short_hash(std::string_view text);

}  // namespace emai
