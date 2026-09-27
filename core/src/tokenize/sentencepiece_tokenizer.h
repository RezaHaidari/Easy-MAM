#pragma once

#include <memory>

#include "config/json_util.h"
#include "config/model_spec.h"
#include "tokenize/tokenizer.h"

namespace sentencepiece {
class SentencePieceProcessor;
}

namespace emai {

// SentencePiece model (e.g. the Gemma tokenizer used by SigLIP 2).
// params: file, add_bos, add_eos, pad_id.
class SentencePieceTokenizer final : public ITokenizer {
public:
    SentencePieceTokenizer(const Json& params, const ModelSpec& spec);
    ~SentencePieceTokenizer() override;

    std::vector<int64_t> encode(std::string_view text, int max_length) const override;
    int64_t pad_id() const override { return pad_id_; }

private:
    std::unique_ptr<sentencepiece::SentencePieceProcessor> sp_;
    bool add_bos_ = false;
    bool add_eos_ = true;
    int64_t pad_id_ = 0;
};

}  // namespace emai
