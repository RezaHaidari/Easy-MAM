#pragma once

#include <string>
#include <string_view>

#include "verify/verifier.h"

namespace emai {

// Backend-independent helpers shared by VLM verifiers.

// Fill the prompt template placeholders from the request.
std::string render_verify_prompt(const VerifyRequest& request);

// Text label placed before each frame image ("Frame at 01:02.5").
std::string frame_label(double time_sec);

// Parse the model's JSON answer; tolerant of text around the JSON object.
// start/end are clamped to the request window. Throws Error(Model) if no valid JSON is found.
VerifyResult parse_verify_response(std::string_view text, const VerifyRequest& request);

// GBNF grammar that constrains generation to the expected JSON object.
const char* verify_json_grammar();

std::string_view to_string(Verdict verdict);

}  // namespace emai
