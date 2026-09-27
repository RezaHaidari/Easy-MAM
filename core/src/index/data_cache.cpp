#include "index/data_cache.h"

#include <chrono>

namespace emai {

std::string file_signature(const fs::path& file) {
    std::error_code ec;
    const auto size = fs::file_size(file, ec);
    if (ec) return {};
    const auto mtime = fs::last_write_time(file, ec);
    if (ec) return {};
    // libc++'s file_clock uses an __int128 rep, which std::to_string has no overload for.
    const auto ns = std::chrono::duration_cast<std::chrono::nanoseconds>(mtime.time_since_epoch()).count();
    return std::to_string(ns) + ":" + std::to_string(size);
}

template <class T>
std::shared_ptr<const T> DataCache::Lru<T>::get(const std::string& key, const std::string& signature) {
    const auto it = by_key.find(key);
    if (it == by_key.end()) return nullptr;
    if (it->second->signature != signature) {  // file changed on disk
        bytes -= it->second->bytes;
        order.erase(it->second);
        by_key.erase(it);
        return nullptr;
    }
    order.splice(order.begin(), order, it->second);
    return it->second->value;
}

template <class T>
void DataCache::Lru<T>::put(const std::string& key, const std::string& signature, std::shared_ptr<const T> value,
                            int64_t size) {
    if (const auto it = by_key.find(key); it != by_key.end()) {
        bytes -= it->second->bytes;
        order.erase(it->second);
        by_key.erase(it);
    }
    order.push_front({key, signature, std::move(value), size});
    by_key[key] = order.begin();
    bytes += size;
}

template <class T>
void DataCache::Lru<T>::evict_to(int64_t max_bytes, size_t max_entries) {
    while (!order.empty() && (bytes > max_bytes || order.size() > max_entries)) {
        bytes -= order.back().bytes;
        by_key.erase(order.back().key);
        order.pop_back();
    }
}

template <class T>
void DataCache::Lru<T>::clear() {
    order.clear();
    by_key.clear();
    bytes = 0;
}

DataCache::DataCache(int64_t index_budget_bytes, size_t max_analyses)
    : index_budget_(index_budget_bytes), max_analyses_(max_analyses) {}

std::shared_ptr<const EmbeddingIndex> DataCache::embeddings(const VideoStore& store, const std::string& encoder_key) {
    const fs::path file = store.embeddings_file(encoder_key);
    const std::string key = path_to_utf8(file);
    const std::string sig = file_signature(file) + "|" + file_signature(file.parent_path() / "index.json");
    {
        std::lock_guard lock(mutex_);
        if (auto hit = indexes_.get(key, sig)) return hit;
    }
    auto loaded = std::make_shared<const EmbeddingIndex>(store.load_embeddings(encoder_key));
    const int64_t size = static_cast<int64_t>(loaded->embeddings.data.size() * sizeof(float) +
                                              loaded->times.size() * sizeof(double));
    std::lock_guard lock(mutex_);
    if (size <= index_budget_) {
        indexes_.put(key, sig, loaded, size);
        indexes_.evict_to(index_budget_, SIZE_MAX);
    }
    return loaded;
}

std::shared_ptr<const AnalysisDocument> DataCache::analysis(const VideoStore& store) {
    const fs::path file = store.analysis_file();
    const std::string sig = file_signature(file);
    if (sig.empty()) return nullptr;
    const std::string key = path_to_utf8(file);
    {
        std::lock_guard lock(mutex_);
        if (auto hit = analyses_.get(key, sig)) return hit;
    }
    auto loaded = std::make_shared<const AnalysisDocument>(AnalysisDocument::load(file));
    std::lock_guard lock(mutex_);
    analyses_.put(key, sig, loaded, 0);
    analyses_.evict_to(INT64_MAX, max_analyses_);
    return loaded;
}

void DataCache::set_index_budget(int64_t bytes) {
    std::lock_guard lock(mutex_);
    index_budget_ = bytes;
    indexes_.evict_to(index_budget_, SIZE_MAX);
}

void DataCache::clear() {
    std::lock_guard lock(mutex_);
    indexes_.clear();
    analyses_.clear();
}

DataCache::Stats DataCache::stats() const {
    std::lock_guard lock(mutex_);
    return {indexes_.bytes, indexes_.order.size(), analyses_.order.size()};
}

}  // namespace emai
