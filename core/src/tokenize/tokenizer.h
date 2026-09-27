#pragma once

#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace emai {

// Text tokenizer for a CLIP-style text encoder.
class ITokenizer {
public:
    virtual ~ITokenizer() = default;
    // Token ids including special tokens, truncated to max_length (the
    // implementation decides which tokens survive truncation). Not padded.
    virtual std::vector<int64_t> encode(std::string_view text, int max_length) const = 0;
    virtual int64_t pad_id() const = 0;
};

}  // namespace emai
