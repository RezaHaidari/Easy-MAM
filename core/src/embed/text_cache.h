#pragma once

#include <functional>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <unordered_map>
#include <vector>

#include "common/fs.h"
#include "common/matrix.h"
#include "embed/embedding_model.h"

namespace emai {

// Memoizes text embeddings per encoder (background prompts, the tag vocabulary and
// recent queries). With a directory set, embeddings also persist on disk, one file
// per encoder key, so later runs do not need to load the text encoder at all.
// The key must change whenever the encoder's output would (model file, precision).
class TextEmbeddingCache {
public:
    using Loader = std::function<std::shared_ptr<IEmbeddingModel>()>;

    // Where embeddings persist; empty = memory only.
    void set_directory(const fs::path& dir);

    // Embeddings of `texts` in order. `load` is called only when some are missing.
    Matrix encode(const Loader& load, const std::string& encoder_key, const std::vector<std::string>& texts);
    Matrix encode(IEmbeddingModel& model, const std::string& encoder_key, const std::vector<std::string>& texts) {
        return encode([&model] { return std::shared_ptr<IEmbeddingModel>(&model, [](IEmbeddingModel*) {}); },
                      encoder_key, texts);
    }

    // Frees the in-memory copy (the files stay).
    void clear();

    static constexpr size_t kMaxEntriesPerEncoder = 20000;

private:
    void load_file(const std::string& encoder_key);   // caller holds mutex_
    void save_file(const std::string& encoder_key);   // caller holds mutex_
    fs::path file_for(const std::string& encoder_key) const;

    std::mutex mutex_;
    fs::path dir_;
    // encoder key -> text -> embedding
    std::unordered_map<std::string, std::unordered_map<std::string, std::vector<float>>> cache_;
    std::set<std::string> loaded_;  // encoder keys whose file was read
};

}  // namespace emai
