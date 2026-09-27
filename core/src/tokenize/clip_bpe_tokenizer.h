#pragma once

#include <array>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "config/json_util.h"
#include "config/model_spec.h"
#include "tokenize/tokenizer.h"

namespace emai {

// OpenAI CLIP byte-level BPE (as used by open_clip, PE and MobileCLIP), loaded
// from a Hugging Face tokenizer.json (model.vocab + model.merges).
// Pipeline: whitespace clean -> lowercase -> CLIP regex split -> byte-to-unicode
// -> BPE with "</w>" word ends -> [bos] ids [eos].
class ClipBpeTokenizer final : public ITokenizer {
public:
    struct Options {
        std::string bos_token = "<|startoftext|>";
        std::string eos_token = "<|endoftext|>";
        int64_t pad_id = 0;
    };

    static ClipBpeTokenizer from_params(const Json& params, const ModelSpec& spec);
    static ClipBpeTokenizer from_tokenizer_json(const Json& tokenizer_json, Options options);

    std::vector<int64_t> encode(std::string_view text, int max_length) const override;
    int64_t pad_id() const override { return options_.pad_id; }

    // Exposed for tests.
    std::vector<std::string> pre_tokenize(std::string_view text) const;

private:
    std::vector<std::string> bpe(const std::string& word) const;

    Options options_;
    std::unordered_map<std::string, int64_t> vocab_;
    std::map<std::pair<std::string, std::string>, int> merge_ranks_;
    std::array<std::string, 256> byte_encoder_;
    int64_t bos_id_ = -1;
    int64_t eos_id_ = -1;
    mutable std::unique_ptr<std::mutex> cache_mutex_ = std::make_unique<std::mutex>();  // heap-held so the tokenizer stays movable
    mutable std::unordered_map<std::string, std::vector<std::string>> cache_;
};

}  // namespace emai
