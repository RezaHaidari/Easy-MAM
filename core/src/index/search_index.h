#pragma once

#include <cstdint>
#include <memory>
#include <mutex>
#include <span>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#include "common/fs.h"
#include "common/matrix.h"
#include "embed/embedding_model.h"

namespace emai {

// What library searches need of every cached media file, kept in memory and up to date,
// so a search reads no files: its kind and length, shot cuts, frame embeddings (half
// precision) and each frame's background statistics, which do not depend on the query
// and are worked out once. Files written under the cache directory mark their media stale
// (a file write observer), so analyses and re-indexing are picked up without polling.
//
// Searches run one at a time: hold mutex() while using it.
class SearchIndex {
public:
    explicit SearchIndex(int64_t budget_bytes);
    ~SearchIndex();
    SearchIndex(const SearchIndex&) = delete;
    SearchIndex& operator=(const SearchIndex&) = delete;

    struct Media {
        std::string key;
        std::string path;  // as recorded when it was indexed (video.json)
        bool is_image = false;
        double duration = 0;

        // Frame embeddings with the encoder searched (none when not indexed with it).
        bool indexed = false;
        double fps = 0;
        int dim = 0;
        std::vector<double> times;
        std::vector<uint16_t> rows;  // L2-normalized, half precision; empty when not resident
        bool resident = false;       // false: over the memory budget, read from disk per search
        std::vector<double> cuts;

        // Per frame, for the background prompts `bg_id`: the best background similarity
        // and (softmax calibration) the sum of exp((bg - best) / t).
        uint64_t bg_id = 0;
        std::vector<float> bg_best, bg_sum;

        size_t frames() const { return times.size(); }
        int64_t bytes() const;
    };

    std::mutex& mutex() { return use_; }

    // The directory whose media are indexed (the engine's cache directory).
    void set_root(const fs::path& cache_dir);
    void set_budget(int64_t bytes);

    // The media with these keys, (re)loaded where new or changed; unknown keys are skipped.
    std::vector<Media*> media(const std::vector<std::string>& keys, const std::string& encoder_key,
                              const std::string& shot_key);
    // Every cached media file.
    std::vector<Media*> all(const std::string& encoder_key, const std::string& shot_key);

    // Its cache was deleted.
    void forget(const std::string& key);

    struct Stats {
        size_t media = 0;
        int64_t resident_bytes = 0;
    };
    Stats stats();

    // The probability of each of `m`'s frames for a query, exactly as score_frames() gives
    // it; `background` is identified by `bg_id`. `loaded` holds the frames when `m` is not
    // resident.
    static std::vector<float> score(Media& m, std::span<const float> concept_vec, const Matrix& background,
                                    uint64_t bg_id, const Calibration& cal, const Matrix* loaded = nullptr);

private:
    void written(const fs::path& file);
    void refresh(const std::vector<std::string>& keys, const std::string& encoder_key, const std::string& shot_key);

    std::mutex use_;
    int64_t budget_;
    int64_t resident_ = 0;
    fs::path root_;
    std::unordered_map<std::string, std::unique_ptr<Media>> media_;
    bool listed_ = false;  // every key under root_ is in media_ (or stale_)
    std::string encoder_key_, shot_key_;

    // Written by other threads (file writes, forget).
    std::mutex stale_mutex_;
    std::string root_text_;  // root_ as compared with written paths
    std::unordered_set<std::string> stale_;
    std::unordered_set<std::string> gone_;
    int observer_ = 0;
};

}  // namespace emai
