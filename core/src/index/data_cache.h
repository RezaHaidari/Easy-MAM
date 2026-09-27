#pragma once

#include <cstdint>
#include <list>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>

#include "analysis/annotations.h"
#include "index/video_index.h"

namespace emai {

// Keeps recently used frame-embedding indexes (LRU, bounded in bytes) and
// parsed scripts (LRU, bounded in count), so repeat searches skip disk reads
// and parsing. Entries are keyed by path + modification time + size, so a
// re-index or re-analysis is picked up automatically. Thread-safe.
class DataCache {
public:
    explicit DataCache(int64_t index_budget_bytes = 256ll << 20, size_t max_analyses = 512);

    std::shared_ptr<const EmbeddingIndex> embeddings(const VideoStore& store, const std::string& encoder_key);
    // nullptr when the video has no analysis.json.
    std::shared_ptr<const AnalysisDocument> analysis(const VideoStore& store);

    void set_index_budget(int64_t bytes);
    void clear();

    struct Stats {
        int64_t index_bytes = 0;
        size_t indexes = 0;
        size_t analyses = 0;
    };
    Stats stats() const;

private:
    template <class T>
    struct Lru {
        struct Entry {
            std::string key;
            std::string signature;
            std::shared_ptr<const T> value;
            int64_t bytes = 0;
        };
        std::list<Entry> order;  // most recent first
        std::unordered_map<std::string, typename std::list<Entry>::iterator> by_key;
        int64_t bytes = 0;

        std::shared_ptr<const T> get(const std::string& key, const std::string& signature);
        void put(const std::string& key, const std::string& signature, std::shared_ptr<const T> value, int64_t bytes);
        void evict_to(int64_t max_bytes, size_t max_entries);
        void clear();
    };

    mutable std::mutex mutex_;
    int64_t index_budget_;
    size_t max_analyses_;
    Lru<EmbeddingIndex> indexes_;
    Lru<AnalysisDocument> analyses_;
};

// "<mtime>:<size>" of a file, or empty when it does not exist.
std::string file_signature(const fs::path& file);

}  // namespace emai
