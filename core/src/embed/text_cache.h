#pragma once

#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

#include "common/matrix.h"
#include "embed/embedding_model.h"

namespace emai {

// Memoizes text embeddings per encoder (background prompts are re-used by every query).
class TextEmbeddingCache {
public:
    Matrix encode(IEmbeddingModel& model, const std::string& encoder_key, const std::vector<std::string>& texts) {
        std::vector<std::string> missing;
        {
            std::lock_guard lock(mutex_);
            for (const auto& t : texts) {
                if (!cache_.contains(encoder_key + '\n' + t)) missing.push_back(t);
            }
        }
        if (!missing.empty()) {
            const Matrix m = model.encode_texts(missing);
            std::lock_guard lock(mutex_);
            if (cache_.size() > 4096) cache_.clear();
            for (int i = 0; i < m.rows; ++i) {
                const auto row = m.row(i);
                cache_[encoder_key + '\n' + missing[static_cast<size_t>(i)]] = std::vector<float>(row.begin(), row.end());
            }
        }
        std::lock_guard lock(mutex_);
        Matrix out;
        for (const auto& t : texts) {
            const auto& v = cache_.at(encoder_key + '\n' + t);
            if (out.rows == 0) out.cols = static_cast<int>(v.size());
            out.data.insert(out.data.end(), v.begin(), v.end());
            ++out.rows;
        }
        return out;
    }

    void clear() {
        std::lock_guard lock(mutex_);
        cache_.clear();
        std::unordered_map<std::string, std::vector<float>>().swap(cache_);  // also drop the bucket array
    }

private:
    std::mutex mutex_;
    std::unordered_map<std::string, std::vector<float>> cache_;
};

}  // namespace emai
