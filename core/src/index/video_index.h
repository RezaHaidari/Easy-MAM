#pragma once

#include <string>
#include <vector>

#include "common/fs.h"
#include "common/image.h"
#include "common/matrix.h"
#include "config/json_util.h"
#include "decode/frame_source.h"
#include "decode/proxy.h"

namespace emai {

struct Thumbnail {
    double time_sec = 0;
    std::string file;  // relative to VideoStore::dir()
};

// Encoder-independent facts about a video (video.json).
struct VideoRecord {
    std::string fingerprint;
    VideoInfo info;
    std::vector<Thumbnail> thumbnails;
};

// Per-encoder frame embeddings (<encoder>/index.json + embeddings.f16).
struct EmbeddingIndex {
    std::string encoder_key;
    double fps = 0;
    std::vector<double> times;
    Matrix embeddings;  // L2-normalized rows
};

// On-disk cache for one video:
//   <cache>/<fingerprint>/video.json
//   <cache>/<fingerprint>/shots-<detector>.json
//   <cache>/<fingerprint>/thumbs/*.jpg
//   <cache>/<fingerprint>/enc-<encoder>/{index.json, embeddings.f16}
//   <cache>/<fingerprint>/proxy.mp4 + proxy.json
class VideoStore {
public:
    VideoStore(const fs::path& cache_dir, std::string fingerprint);

    const fs::path& dir() const { return dir_; }
    const std::string& fingerprint() const { return fingerprint_; }

    bool has_record() const;
    VideoRecord load_record() const;
    void save_record(const VideoRecord& record) const;

    bool has_shots(const std::string& detector_key) const;
    std::vector<double> load_shots(const std::string& detector_key) const;
    void save_shots(const std::string& detector_key, const std::vector<double>& cuts) const;

    bool has_embeddings(const std::string& encoder_key, double fps) const;
    bool has_embeddings(const std::string& encoder_key) const;  // at any sampling rate
    EmbeddingIndex load_embeddings(const std::string& encoder_key) const;
    void save_embeddings(const EmbeddingIndex& index) const;

    fs::path thumbnails_dir() const { return dir_ / "thumbs"; }
    fs::path embeddings_file(const std::string& encoder_key) const { return encoder_dir(encoder_key) / "embeddings.f16"; }
    fs::path analysis_file() const { return dir_ / "analysis.json"; }

    // Lightweight copy of the video (proxy.mp4 + proxy.json).
    fs::path proxy_file() const { return dir_ / "proxy.mp4"; }
    bool has_proxy() const;
    ProxyInfo load_proxy() const;
    void save_proxy(const ProxyInfo& info) const;
    void remove_proxy() const;
    // Writes a JPEG; returns the path relative to dir().
    std::string write_thumbnail(const ImageRGB8& image, const std::string& name) const;

private:
    fs::path encoder_dir(const std::string& encoder_key) const;
    fs::path dir_;
    std::string fingerprint_;
};

// Make a string safe for use as a directory name.
std::string sanitize_key(std::string_view key);

// Encode RGB to JPEG in memory (stb_image_write).
std::string encode_jpeg(const ImageRGB8& image, int quality = 85);

}  // namespace emai
