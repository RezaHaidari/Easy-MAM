#pragma once

#include <cstdint>
#include <functional>
#include <string>
#include <string_view>
#include <vector>

#include "common/cancel.h"
#include "verify/verifier.h"

namespace emai {

// One free-form request to a (vision-)language model: the assistant features (Find/Work
// replies, translation, summaries, tag and title suggestions) ask through this.
struct ChatTurn {
    std::string role;  // user | assistant
    std::string content;
};

struct GenerateRequest {
    std::string system;  // system prompt; empty = none
    std::vector<ChatTurn> history;  // earlier turns of the conversation, oldest first
    std::string prompt;  // the user's message
    std::vector<VerifyFrame> images;  // shown before the prompt (vision models only)
    int image_max_side = 0;           // 0 = the model's image_max_side
    std::string grammar;  // GBNF the answer must follow; empty = free text
    int max_tokens = 1024;
    float temperature = 0.7f;  // <= 0: greedy
    float top_p = 0.9f;
    int top_k = 40;
    float repeat_penalty = 1.05f;  // 1 = off
    uint32_t seed = 0;             // 0 = random
    bool think = false;  // let thinking models reason first (hidden from the output)
};

struct GenerateOutcome {
    std::string text;           // everything streamed (without any reasoning block)
    int prompt_tokens = 0;
    int tokens = 0;             // generated tokens, reasoning included
    std::string finish = "stop";  // stop | length
};

// Text generation with a streamed answer. `on_text` receives complete UTF-8 pieces in order.
class ITextGenerator {
public:
    virtual ~ITextGenerator() = default;
    virtual bool supports_images() const = 0;
    virtual GenerateOutcome generate_text(const GenerateRequest& request,
                                          const std::function<void(std::string_view)>& on_text,
                                          const CancelToken& cancel) = 0;
};

}  // namespace emai
