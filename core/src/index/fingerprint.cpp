#include "index/fingerprint.h"

#include <algorithm>
#include <cstdint>
#include <format>
#include <fstream>
#include <vector>

#include "common/error.h"

namespace emai {
namespace {

constexpr uint64_t kFnvOffset = 1469598103934665603ull;
constexpr uint64_t kFnvPrime = 1099511628211ull;

uint64_t fnv1a(uint64_t h, const char* data, size_t n) {
    for (size_t i = 0; i < n; ++i) {
        h ^= static_cast<unsigned char>(data[i]);
        h *= kFnvPrime;
    }
    return h;
}

}  // namespace

std::string video_fingerprint(const fs::path& path) {
    std::error_code ec;
    const uintmax_t size = fs::file_size(path, ec);
    if (ec) throw Error(ErrorCode::NotFound, "cannot read video file: " + path_to_utf8(path));
    std::ifstream in(path, std::ios::binary);
    if (!in) throw Error(ErrorCode::Io, "cannot open video file: " + path_to_utf8(path));

    constexpr size_t kBlock = 1 << 20;
    std::vector<char> buf(kBlock);
    uint64_t h = kFnvOffset;
    const uint64_t size64 = size;
    h = fnv1a(h, reinterpret_cast<const char*>(&size64), sizeof(size64));
    in.read(buf.data(), static_cast<std::streamsize>(std::min<uintmax_t>(kBlock, size)));
    h = fnv1a(h, buf.data(), static_cast<size_t>(in.gcount()));
    if (size > kBlock) {
        const uintmax_t tail = std::min<uintmax_t>(kBlock, size - kBlock);
        in.clear();
        in.seekg(static_cast<std::streamoff>(size - tail));
        in.read(buf.data(), static_cast<std::streamsize>(tail));
        h = fnv1a(h, buf.data(), static_cast<size_t>(in.gcount()));
    }
    return std::format("{:016x}", h);
}

bool valid_media_key(std::string_view key) {
    if (key.empty() || key.size() > 64 || key == "." || key == "..") return false;
    return std::all_of(key.begin(), key.end(), [](char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '_' ||
               c == '-';
    });
}

std::string media_key(const Json& request, const fs::path& path) {
    const std::string key = get_or<std::string>(request, "key", "");
    if (key.empty()) return video_fingerprint(path);
    if (!valid_media_key(key)) throw Error(ErrorCode::InvalidArgument, "invalid media key '" + key + "'");
    return key;
}

std::string short_hash(std::string_view text) {
    return std::format("{:08x}", static_cast<uint32_t>(fnv1a(kFnvOffset, text.data(), text.size()) >> 32));
}

}  // namespace emai
