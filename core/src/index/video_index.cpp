#include "index/video_index.h"

#include <cmath>
#include <cstring>

#include "common/error.h"
#include "common/fp16.h"

#define STB_IMAGE_WRITE_IMPLEMENTATION
#define STBIW_WINDOWS_UTF8
#include <stb_image_write.h>

namespace emai {

std::string sanitize_key(std::string_view key) {
    std::string out;
    for (char c : key) {
        const bool ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' ||
                        c == '_' || c == '.';
        out.push_back(ok ? c : '_');
    }
    return out.empty() ? "_" : out;
}

std::string encode_jpeg(const ImageRGB8& image, int quality) {
    std::string out;
    auto sink = [](void* ctx, void* data, int size) {
        static_cast<std::string*>(ctx)->append(static_cast<const char*>(data), static_cast<size_t>(size));
    };
    if (!stbi_write_jpg_to_func(sink, &out, image.width, image.height, 3, image.pixels.data(), quality)) {
        throw Error(ErrorCode::Io, "JPEG encoding failed");
    }
    return out;
}

VideoStore::VideoStore(const fs::path& cache_dir, std::string fingerprint)
    : dir_(cache_dir / fingerprint), fingerprint_(std::move(fingerprint)) {}

fs::path VideoStore::encoder_dir(const std::string& encoder_key) const { return dir_ / ("enc-" + sanitize_key(encoder_key)); }

bool VideoStore::has_record() const { return fs::exists(dir_ / "video.json"); }

VideoRecord VideoStore::load_record() const {
    const Json j = parse_json(read_text_file(dir_ / "video.json"), "video.json");
    VideoRecord r;
    r.fingerprint = get_or<std::string>(j, "fingerprint", fingerprint_);
    const Json info = get_or<Json>(j, "info", Json::object());
    r.info.path = get_or<std::string>(info, "path", "");
    r.info.container = get_or<std::string>(info, "container", "");
    r.info.video_codec = get_or<std::string>(info, "video_codec", "");
    r.info.duration_sec = get_or(info, "duration_sec", 0.0);
    r.info.fps = get_or(info, "fps", 0.0);
    r.info.width = get_or(info, "width", 0);
    r.info.height = get_or(info, "height", 0);
    r.info.frame_count = get_or<int64_t>(info, "frame_count", 0);
    r.info.has_audio = get_or(info, "has_audio", false);
    r.info.is_image = get_or(info, "is_image", false);
    for (const Json& t : get_or<Json>(j, "thumbnails", Json::array())) {
        r.thumbnails.push_back({get_or(t, "time_sec", 0.0), get_or<std::string>(t, "file", "")});
    }
    return r;
}

void VideoStore::save_record(const VideoRecord& r) const {
    Json thumbs = Json::array();
    for (const Thumbnail& t : r.thumbnails) thumbs.push_back({{"time_sec", t.time_sec}, {"file", t.file}});
    const Json j{{"schema", 1}, {"fingerprint", r.fingerprint}, {"info", r.info.to_json()}, {"thumbnails", thumbs}};
    write_file_atomic(dir_ / "video.json", j.dump(2));
}

bool VideoStore::has_shots(const std::string& key) const {
    return fs::exists(dir_ / ("shots-" + sanitize_key(key) + ".json"));
}

std::vector<double> VideoStore::load_shots(const std::string& key) const {
    const fs::path p = dir_ / ("shots-" + sanitize_key(key) + ".json");
    return get_or<std::vector<double>>(parse_json(read_text_file(p), "shots"), "cuts", {});
}

void VideoStore::save_shots(const std::string& key, const std::vector<double>& cuts) const {
    write_file_atomic(dir_ / ("shots-" + sanitize_key(key) + ".json"), Json{{"detector", key}, {"cuts", cuts}}.dump());
}

bool VideoStore::has_embeddings(const std::string& encoder_key, double fps) const {
    const fs::path meta = encoder_dir(encoder_key) / "index.json";
    if (!fs::exists(meta) || !fs::exists(encoder_dir(encoder_key) / "embeddings.f16")) return false;
    try {
        const Json j = parse_json(read_text_file(meta), "index.json");
        return std::abs(get_or(j, "fps", 0.0) - fps) < 1e-6;
    } catch (const Error&) {
        return false;
    }
}

bool VideoStore::has_proxy() const { return fs::exists(proxy_file()) && fs::exists(dir_ / "proxy.json"); }

ProxyInfo VideoStore::load_proxy() const {
    return ProxyInfo::from_json(parse_json(read_text_file(dir_ / "proxy.json"), "proxy.json"));
}

void VideoStore::save_proxy(const ProxyInfo& info) const { write_file_atomic(dir_ / "proxy.json", info.to_json().dump(2)); }

void VideoStore::remove_proxy() const {
    std::error_code ec;
    fs::remove(dir_ / "proxy.json", ec);
    fs::remove(proxy_file(), ec);
}

bool VideoStore::has_embeddings(const std::string& encoder_key) const {
    return fs::exists(encoder_dir(encoder_key) / "index.json") && fs::exists(encoder_dir(encoder_key) / "embeddings.f16");
}

EmbeddingIndex VideoStore::load_embeddings(const std::string& encoder_key) const {
    const fs::path d = encoder_dir(encoder_key);
    if (!fs::exists(d / "index.json")) {
        throw Error(ErrorCode::NotIndexed, "video is not indexed with encoder '" + encoder_key + "'");
    }
    const Json j = parse_json(read_text_file(d / "index.json"), "index.json");
    EmbeddingIndex idx;
    idx.encoder_key = encoder_key;
    idx.fps = get_or(j, "fps", 0.0);
    idx.times = get_or<std::vector<double>>(j, "times", {});
    const int dim = get_or(j, "dim", 0);
    const std::string raw = read_binary_file(d / "embeddings.f16");
    const size_t count = idx.times.size();
    if (raw.size() != count * static_cast<size_t>(dim) * 2) {
        throw Error(ErrorCode::NotIndexed, "embedding index is corrupt; re-index the video");
    }
    idx.embeddings = Matrix(static_cast<int>(count), dim);
    for (size_t i = 0; i < idx.embeddings.data.size(); ++i) {
        uint16_t h;
        std::memcpy(&h, raw.data() + i * 2, 2);
        idx.embeddings.data[i] = half_to_float(h);
    }
    return idx;
}

void VideoStore::save_embeddings(const EmbeddingIndex& idx) const {
    const fs::path d = encoder_dir(idx.encoder_key);
    std::string raw(idx.embeddings.data.size() * 2, '\0');
    for (size_t i = 0; i < idx.embeddings.data.size(); ++i) {
        const uint16_t h = float_to_half(idx.embeddings.data[i]);
        std::memcpy(raw.data() + i * 2, &h, 2);
    }
    write_file_atomic(d / "embeddings.f16", raw);
    const Json j{{"schema", 1},           {"encoder", idx.encoder_key},  {"fps", idx.fps},
                 {"dim", idx.embeddings.cols}, {"count", idx.times.size()}, {"times", idx.times}};
    write_file_atomic(d / "index.json", j.dump());
}

std::string VideoStore::write_thumbnail(const ImageRGB8& image, const std::string& name) const {
    const std::string rel = "thumbs/" + name;
    write_file_atomic(dir_ / rel, encode_jpeg(image));
    return rel;
}

}  // namespace emai
