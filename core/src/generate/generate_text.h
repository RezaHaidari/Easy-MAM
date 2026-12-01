#pragma once

#include <string>
#include <string_view>

#include "config/json_util.h"
#include "generate/text_generator.h"

namespace emai {

// Backend-independent parts of free-form generation (emai_generate).

// Reads {"prompt", "system", "history", "json", "schema", "grammar", "max_tokens", "temperature",
// "top_p", "top_k", "repeat_penalty", "seed", "think", "image_max_side"} (images are loaded by the job).
// Throws Error(InvalidArgument) for a missing prompt or a bad schema.
GenerateRequest parse_generate_request(const Json& request);

// GBNF for any JSON object or array (the "json": true hint).
const char* json_any_grammar();

// GBNF for values following a JSON Schema: type (or a list of types), properties (all are
// produced, in order), items with minItems/maxItems, enum, const, anyOf/oneOf, maxLength.
// Unknown keywords are ignored. Throws Error(InvalidArgument) for a schema it cannot read.
std::string json_schema_grammar(const Json& schema);

// Holds back a trailing, incomplete UTF-8 sequence, so every piece handed on is valid text
// (a token can end in the middle of a character).
class Utf8Joiner {
public:
    std::string feed(std::string_view bytes);
    std::string flush();  // whatever is left (invalid at the very end of a stream)

private:
    std::string pending_;
};

// Removes a leading reasoning block ("<think>...</think>") from a streamed answer; everything
// after it passes through unchanged, as soon as it arrives.
class ReasoningFilter {
public:
    std::string feed(std::string_view text);
    std::string flush();
    bool reasoning() const { return state_ == State::Inside; }

private:
    enum class State { Start, Inside, After, Pass };
    State state_ = State::Start;
    std::string buffer_;
};

}  // namespace emai
