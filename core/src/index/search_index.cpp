#include "index/search_index.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <thread>

#include "common/error.h"
#include "common/fp16.h"
#include "common/log.h"
#include "config/json_util.h"
#include "index/fingerprint.h"
#include "index/video_index.h"

namespace emai {
namespace {

std::string normal_text(const fs::path& p) { return path_to_utf8(p.lexically_normal()); }

// Everything a search needs of one cached media file (files only; no locks held).
std::unique_ptr<SearchIndex::Media> load_media(const fs::path& root, const std::string& key,
                                               const std::string& encoder_key, const std::string& shot_key) {
    auto m = std::make_unique<SearchIndex::Media>();
    m->key = key;
    const VideoStore store(root, key);
    try {
        if (store.has_record()) {
            const VideoRecord r = store.load_record();
            m->path = r.info.path;
            m->is_image = r.info.is_image;
            m->duration = r.info.duration_sec;
        }
        if (!encoder_key.empty() && store.has_embeddings(encoder_key)) {
            const fs::path file = store.embeddings_file(encoder_key);
            const Json j = parse_json(read_text_file(file.parent_path() / "index.json"), "index.json");
            m->fps = get_or(j, "fps", 0.0);
            m->dim = get_or(j, "dim", 0);
            m->times = get_or<std::vector<double>>(j, "times", {});
            const std::string raw = read_binary_file(file);
            if (m->dim > 0 && !m->times.empty() && raw.size() == m->times.size() * static_cast<size_t>(m->dim) * 2) {
                m->rows.resize(raw.size() / 2);
                std::memcpy(m->rows.data(), raw.data(), raw.size());
                m->indexed = true;
                m->resident = true;
            } else {
                m->times.clear();
            }
        }
        if (!m->is_image && !shot_key.empty() && store.has_shots(shot_key)) m->cuts = store.load_shots(shot_key);
    } catch (const std::exception& e) {
        log_debug("search index: {} unreadable: {}", key, e.what());
    }
    return m;
}

void to_floats(const uint16_t* half, int dim, float* out) {
    for (int c = 0; c < dim; ++c) out[c] = half_to_float(half[c]);
}

}  // namespace

int64_t SearchIndex::Media::bytes() const {
    return static_cast<int64_t>(rows.size() * sizeof(uint16_t) + times.size() * sizeof(double) +
                                (bg_best.size() + bg_sum.size()) * sizeof(float) + cuts.size() * sizeof(double) +
                                path.size() + sizeof(Media));
}

SearchIndex::SearchIndex(int64_t budget_bytes) : budget_(budget_bytes) {
    observer_ = add_file_write_observer([this](const fs::path& file) { written(file); });
}

SearchIndex::~SearchIndex() { remove_file_write_observer(observer_); }

void SearchIndex::set_root(const fs::path& cache_dir) {
    std::lock_guard lock(use_);
    const std::string text = normal_text(cache_dir);
    {
        std::lock_guard s(stale_mutex_);
        if (text == root_text_) return;
        root_text_ = text;
        stale_.clear();
        gone_.clear();
    }
    root_ = cache_dir;
    media_.clear();
    resident_ = 0;
    listed_ = false;
}

void SearchIndex::set_budget(int64_t bytes) {
    std::lock_guard lock(use_);
    budget_ = bytes;
}

void SearchIndex::written(const fs::path& file) {
    // <root>/<key>/video.json, analysis.json, shots-*.json or <root>/<key>/enc-*/index.json ...
    std::lock_guard lock(stale_mutex_);
    if (root_text_.empty()) return;
    fs::path dir = file.parent_path();
    for (int up = 0; up < 2 && !dir.empty(); ++up, dir = dir.parent_path()) {
        if (normal_text(dir.parent_path()) != root_text_) continue;
        const std::string key = path_to_utf8(dir.filename());
        if (valid_media_key(key)) {
            stale_.insert(key);
            gone_.erase(key);
        }
        return;
    }
}

void SearchIndex::forget(const std::string& key) {
    std::lock_guard lock(stale_mutex_);
    gone_.insert(key);
    stale_.erase(key);
}

void SearchIndex::refresh(const std::vector<std::string>& keys, const std::string& encoder_key,
                          const std::string& shot_key) {
    // caller holds use_
    if (encoder_key != encoder_key_ || shot_key != shot_key_) {  // another encoder: start over
        media_.clear();
        resident_ = 0;
        encoder_key_ = encoder_key;
        shot_key_ = shot_key;
    }
    std::unordered_set<std::string> stale, gone;
    {
        std::lock_guard lock(stale_mutex_);
        stale.swap(stale_);
        gone.swap(gone_);
    }
    for (const std::string& key : gone) {
        if (const auto it = media_.find(key); it != media_.end()) {
            resident_ -= it->second->bytes();
            media_.erase(it);
        }
    }
    std::vector<std::string> load;
    for (const std::string& key : keys) {
        if (gone.contains(key)) continue;
        if (!media_.contains(key) || stale.contains(key)) load.push_back(key);
    }
    // Stale media not asked for now are reloaded when they are.
    for (const std::string& key : stale) {
        if (const auto it = media_.find(key); it != media_.end() && std::find(load.begin(), load.end(), key) == load.end()) {
            resident_ -= it->second->bytes();
            media_.erase(it);
        }
    }
    if (load.empty()) return;

    // Reading thousands of small files: a few threads (the first search after a start).
    std::vector<std::unique_ptr<Media>> loaded(load.size());
    const size_t threads =
        load.size() < 64 ? 1 : std::clamp<size_t>(std::thread::hardware_concurrency() / 2, 1, 8);
    auto work = [&](size_t t) {
        for (size_t i = t; i < load.size(); i += threads) loaded[i] = load_media(root_, load[i], encoder_key, shot_key);
    };
    if (threads == 1) {
        work(0);
    } else {
        std::vector<std::thread> pool;
        for (size_t t = 0; t < threads; ++t) pool.emplace_back(work, t);
        for (auto& th : pool) th.join();
    }
    for (size_t i = 0; i < load.size(); ++i) {
        auto& m = loaded[i];
        if (const auto it = media_.find(load[i]); it != media_.end()) resident_ -= it->second->bytes();
        // Images are one frame each and always stay; long videos beyond the budget are read per search.
        if (!m->is_image && m->resident && resident_ + m->bytes() > budget_) {
            m->rows.clear();
            m->rows.shrink_to_fit();
            m->resident = false;
        }
        resident_ += m->bytes();
        media_[load[i]] = std::move(m);
    }
    if (load.size() >= 64) {
        log_info("search index: {} media loaded ({} MB in memory)", load.size(), resident_ >> 20);
    }
}

std::vector<SearchIndex::Media*> SearchIndex::media(const std::vector<std::string>& keys,
                                                    const std::string& encoder_key, const std::string& shot_key) {
    refresh(keys, encoder_key, shot_key);
    std::vector<Media*> out;
    out.reserve(keys.size());
    for (const std::string& key : keys) {
        // (Nothing cached yet is remembered too, so it is not looked for again until written.)
        const auto it = media_.find(key);
        if (it != media_.end() && (!it->second->path.empty() || it->second->indexed)) out.push_back(it->second.get());
    }
    return out;
}

std::vector<SearchIndex::Media*> SearchIndex::all(const std::string& encoder_key, const std::string& shot_key) {
    std::vector<std::string> keys;
    if (!listed_ || encoder_key != encoder_key_ || shot_key != shot_key_) {
        std::error_code ec;
        for (const auto& e : fs::directory_iterator(root_, ec)) {
            const std::string key = path_to_utf8(e.path().filename());
            if (valid_media_key(key) && e.is_directory(ec)) keys.push_back(key);
        }
        listed_ = true;
    } else {
        keys.reserve(media_.size());
        for (const auto& [key, _] : media_) keys.push_back(key);
        std::lock_guard lock(stale_mutex_);
        for (const std::string& key : stale_) {
            if (!media_.contains(key)) keys.push_back(key);  // new since the last search
        }
    }
    std::vector<Media*> out = media(keys, encoder_key, shot_key);
    std::erase_if(out, [](const Media* m) { return m->path.empty(); });  // (no record: nothing to show)
    return out;
}

SearchIndex::Stats SearchIndex::stats() {
    std::lock_guard lock(use_);
    return {media_.size(), resident_};
}

std::vector<float> SearchIndex::score(Media& m, std::span<const float> concept_vec, const Matrix& background,
                                      uint64_t bg_id, const Calibration& cal, const Matrix* loaded) {
    const size_t n = loaded ? static_cast<size_t>(loaded->rows) : m.frames();
    const int dim = loaded ? loaded->cols : m.dim;
    std::vector<float> out(n);
    if (n == 0 || dim != static_cast<int>(concept_vec.size())) return {};
    const bool has_bg = background.rows > 0 && background.cols == dim;
    const float t = std::max(1e-6f, cal.temperature);

    // Background statistics: per frame, independent of the query.
    std::vector<float> local_best, local_sum;
    const bool cache = !loaded;
    const bool fresh = cache && m.bg_id == bg_id && m.bg_best.size() == n;
    std::vector<float>& best = cache ? m.bg_best : local_best;
    std::vector<float>& sum = cache ? m.bg_sum : local_sum;
    std::vector<float> frame(static_cast<size_t>(dim));
    auto row = [&](size_t i) -> const float* {
        if (loaded) return loaded->row(static_cast<int>(i)).data();
        to_floats(m.rows.data() + i * static_cast<size_t>(dim), dim, frame.data());
        return frame.data();
    };
    if (!fresh && has_bg && cal.type != Calibration::Type::Raw) {
        best.assign(n, -std::numeric_limits<float>::infinity());
        sum.assign(cal.type == Calibration::Type::Softmax ? n : 0, 0.0f);
        std::vector<float> sims(static_cast<size_t>(background.rows));
        for (size_t i = 0; i < n; ++i) {
            const std::span<const float> f(row(i), static_cast<size_t>(dim));
            for (int b = 0; b < background.rows; ++b) {
                sims[static_cast<size_t>(b)] = dot(f, background.row(b));
                best[i] = std::max(best[i], sims[static_cast<size_t>(b)]);
            }
            if (!sum.empty()) {
                double s = 0;
                for (float v : sims) s += std::exp((v - best[i]) / t);
                sum[i] = static_cast<float>(s);
            }
        }
        if (cache) m.bg_id = bg_id;
    }
    for (size_t i = 0; i < n; ++i) {
        const float sc = dot(std::span<const float>(row(i), static_cast<size_t>(dim)), concept_vec);
        float p = 0.0f;
        switch (cal.type) {
            case Calibration::Type::Sigmoid: {
                const float margin = sc - (has_bg ? best[i] : 0.0f);
                p = 1.0f / (1.0f + std::exp(-cal.slope * (margin - cal.center)));
                break;
            }
            case Calibration::Type::Softmax: {
                const double a = sc / t;
                if (!has_bg) {
                    p = 1.0f;
                    break;
                }
                const double b = best[i] / t;
                const double top = std::max(a, b);
                const double num = std::exp(a - top);
                p = static_cast<float>(num / (num + sum[i] * std::exp(b - top)));
                break;
            }
            case Calibration::Type::Raw: p = std::clamp(sc, 0.0f, 1.0f); break;
        }
        out[i] = p;
    }
    return out;
}

}  // namespace emai
