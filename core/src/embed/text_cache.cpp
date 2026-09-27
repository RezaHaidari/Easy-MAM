#include "embed/text_cache.h"

#include <cstring>
#include <fstream>

#include "common/error.h"
#include "common/log.h"
#include "index/fingerprint.h"

namespace emai {
namespace {

constexpr char kMagic[8] = {'E', 'M', 'A', 'I', 'T', 'X', 'T', '1'};

template <class T>
void put(std::string& out, const T& v) {
    out.append(reinterpret_cast<const char*>(&v), sizeof(T));
}

template <class T>
bool get(const std::string& in, size_t& pos, T& v) {
    if (pos + sizeof(T) > in.size()) return false;
    std::memcpy(&v, in.data() + pos, sizeof(T));
    pos += sizeof(T);
    return true;
}

}  // namespace

void TextEmbeddingCache::set_directory(const fs::path& dir) {
    std::lock_guard lock(mutex_);
    if (dir == dir_) return;
    dir_ = dir;
    loaded_.clear();
}

fs::path TextEmbeddingCache::file_for(const std::string& encoder_key) const {
    return dir_ / (short_hash(encoder_key) + ".bin");
}

void TextEmbeddingCache::load_file(const std::string& encoder_key) {
    if (dir_.empty() || !loaded_.insert(encoder_key).second) return;
    const fs::path file = file_for(encoder_key);
    std::error_code ec;
    if (!fs::exists(file, ec)) return;
    try {
        std::ifstream in(file, std::ios::binary);
        const std::string data((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
        size_t pos = sizeof(kMagic);
        if (data.size() < pos || std::memcmp(data.data(), kMagic, sizeof(kMagic)) != 0) return;
        uint32_t key_len = 0, dim = 0, count = 0;
        if (!get(data, pos, key_len) || pos + key_len > data.size()) return;
        if (data.compare(pos, key_len, encoder_key) != 0) return;  // hash collision: ignore
        pos += key_len;
        if (!get(data, pos, dim) || !get(data, pos, count)) return;
        auto& entries = cache_[encoder_key];
        for (uint32_t i = 0; i < count; ++i) {
            uint32_t len = 0;
            if (!get(data, pos, len) || pos + len + size_t{dim} * sizeof(float) > data.size()) return;
            std::string text = data.substr(pos, len);
            pos += len;
            std::vector<float> v(dim);
            std::memcpy(v.data(), data.data() + pos, size_t{dim} * sizeof(float));
            pos += size_t{dim} * sizeof(float);
            entries.try_emplace(std::move(text), std::move(v));
        }
        log_debug("text embeddings: {} cached for '{}'", count, encoder_key);
    } catch (const std::exception& e) {
        log_debug("cannot read text embedding cache: {}", e.what());
    }
}

void TextEmbeddingCache::save_file(const std::string& encoder_key) {
    if (dir_.empty()) return;
    const auto it = cache_.find(encoder_key);
    if (it == cache_.end() || it->second.empty()) return;
    const uint32_t dim = static_cast<uint32_t>(it->second.begin()->second.size());
    std::string out(kMagic, sizeof(kMagic));
    put(out, static_cast<uint32_t>(encoder_key.size()));
    out += encoder_key;
    put(out, dim);
    uint32_t count = 0;
    std::string body;
    for (const auto& [text, v] : it->second) {
        if (v.size() != dim) continue;
        put(body, static_cast<uint32_t>(text.size()));
        body += text;
        body.append(reinterpret_cast<const char*>(v.data()), v.size() * sizeof(float));
        ++count;
    }
    put(out, count);
    out += body;
    try {
        fs::create_directories(dir_);
        write_file_atomic(file_for(encoder_key), out);
    } catch (const std::exception& e) {
        log_debug("cannot write text embedding cache: {}", e.what());
    }
}

Matrix TextEmbeddingCache::encode(const Loader& load, const std::string& encoder_key,
                                  const std::vector<std::string>& texts) {
    std::vector<std::string> missing;
    {
        std::lock_guard lock(mutex_);
        load_file(encoder_key);
        const auto& entries = cache_[encoder_key];
        std::set<std::string> seen;
        for (const auto& t : texts) {
            if (!entries.contains(t) && seen.insert(t).second) missing.push_back(t);
        }
    }
    if (!missing.empty()) {
        const std::shared_ptr<IEmbeddingModel> model = load();
        if (!model) throw Error(ErrorCode::InvalidArgument, "no frame encoder model is configured");
        const Matrix m = model->encode_texts(missing);
        std::lock_guard lock(mutex_);
        auto& entries = cache_[encoder_key];
        if (entries.size() + missing.size() > kMaxEntriesPerEncoder) entries.clear();
        for (int i = 0; i < m.rows; ++i) {
            const auto row = m.row(i);
            entries[missing[static_cast<size_t>(i)]] = std::vector<float>(row.begin(), row.end());
        }
        save_file(encoder_key);
    }
    std::lock_guard lock(mutex_);
    const auto& entries = cache_.at(encoder_key);
    Matrix out;
    for (const auto& t : texts) {
        const auto& v = entries.at(t);
        if (out.rows == 0) out.cols = static_cast<int>(v.size());
        out.data.insert(out.data.end(), v.begin(), v.end());
        ++out.rows;
    }
    return out;
}

void TextEmbeddingCache::clear() {
    std::lock_guard lock(mutex_);
    decltype(cache_)().swap(cache_);  // also drop the bucket arrays
    loaded_.clear();                 // re-read from disk on next use
}

}  // namespace emai
