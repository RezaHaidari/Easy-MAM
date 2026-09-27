#pragma once

#include <string>
#include <vector>

#include "common/cancel.h"
#include "config/json_util.h"
#include "verify/verifier.h"

namespace emai {

// Structured description of one video segment, produced by a vision-language model.
struct SceneDescription {
    std::string summary;                 // one or two sentences
    std::string setting;                 // where it happens
    std::vector<std::string> actions;    // "horse galloping", "man serving a tennis ball"
    std::vector<std::string> people;     // "woman in red dress speaking to camera"
    std::vector<std::string> animals;
    std::vector<std::string> objects;
    std::vector<std::string> text;       // readable on-screen text (captions, scoreboard, jerseys)
    std::string sport;                   // "soccer", "" when none
    std::vector<std::string> teams;      // team names when identifiable
    std::string score;                   // scoreboard score when visible
    std::vector<std::string> safety;     // revealing_clothing, nudity, alcohol, smoking, violence, weapon, blood, drugs
    std::vector<std::string> tags;       // short free keywords

    Json to_json() const;
    static SceneDescription from_json(const Json& j);

    // Normalized search keywords from every field.
    std::vector<std::string> keywords() const;
};

struct DescribeRequest {
    double start_sec = 0;
    double end_sec = 0;
    std::vector<VerifyFrame> frames;
    std::string prompt_template;  // {{start}}, {{end}}, {{start_sec}}, {{end_sec}}, {{frames}}
};

// Writes a structured description of a segment ("describe everything" mode).
class ISceneDescriber {
public:
    virtual ~ISceneDescriber() = default;
    virtual SceneDescription describe(const DescribeRequest& request, const CancelToken& cancel) = 0;
};

// Backend-independent helpers.
std::string render_describe_prompt(const DescribeRequest& request);
SceneDescription parse_scene_description(std::string_view text);
const char* describe_json_grammar();
const std::vector<std::string>& safety_labels();

// Lowercase, collapse whitespace, strip surrounding punctuation.
std::string normalize_keyword(std::string_view s);

}  // namespace emai
