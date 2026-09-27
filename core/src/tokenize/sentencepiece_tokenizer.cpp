#include "tokenize/sentencepiece_tokenizer.h"

#include <sentencepiece_processor.h>

#include "common/error.h"

namespace emai {

SentencePieceTokenizer::SentencePieceTokenizer(const Json& params, const ModelSpec& spec)
    : sp_(std::make_unique<sentencepiece::SentencePieceProcessor>()) {
    const fs::path file = resolve_model_file(spec, get_or<std::string>(params, "file", "tokenizer.model"));
    const auto status = sp_->LoadFromSerializedProto(read_binary_file(file));
    if (!status.ok()) throw Error(ErrorCode::Model, "cannot load SentencePiece model: " + status.ToString());
    add_bos_ = get_or(params, "add_bos", add_bos_);
    add_eos_ = get_or(params, "add_eos", add_eos_);
    pad_id_ = get_or<int64_t>(params, "pad_id", sp_->pad_id() >= 0 ? sp_->pad_id() : 0);
}

SentencePieceTokenizer::~SentencePieceTokenizer() = default;

std::vector<int64_t> SentencePieceTokenizer::encode(std::string_view text, int max_length) const {
    std::vector<int> pieces;
    const auto status = sp_->Encode(text, &pieces);
    if (!status.ok()) throw Error(ErrorCode::Model, "SentencePiece encode failed: " + status.ToString());
    std::vector<int64_t> ids;
    if (add_bos_) ids.push_back(sp_->bos_id());
    ids.insert(ids.end(), pieces.begin(), pieces.end());
    const int reserve_eos = add_eos_ ? 1 : 0;
    if (max_length > 0 && static_cast<int>(ids.size()) + reserve_eos > max_length) {
        ids.resize(static_cast<size_t>(std::max(0, max_length - reserve_eos)));
    }
    if (add_eos_) ids.push_back(sp_->eos_id());
    return ids;
}

}  // namespace emai
