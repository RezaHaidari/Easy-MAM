#pragma once

#include <string>
#include <vector>

#include "common/fs.h"
#include "config/json_util.h"

namespace emai {

// One piece of extracted knowledge about a time range of a video.
//   kind = scene   : VLM description of a segment (data holds the SceneDescription)
//          speech  : transcribed speech
//          tag     : vocabulary concept detected by the frame encoder
//          safety  : content flag (from the vocabulary scan or the VLM)
struct Annotation {
    std::string id;
    std::string kind;
    std::string source;    // stage that produced it: tags | speech | scenes
    double start = 0;
    double end = 0;
    float confidence = 0;
    std::string text;      // human-readable text (summary, transcript, tag name)
    std::string label;     // tag/safety label, empty for scene/speech
    std::string category;  // vocabulary category (activity, sport, animal ...) or source
    std::vector<std::string> keywords;
    Json data;  // scene fields for kind == scene

    Json to_json() const;
    static Annotation from_json(const Json& j);
};

struct KeywordCount {
    std::string keyword;
    int count = 0;
    double first = 0;  // first occurrence (seconds)
};

// Everything extracted from one video (<cache>/<fingerprint>/analysis.json).
struct AnalysisDocument {
    std::string depth;
    std::string encoder;
    std::vector<std::string> stages;  // which stages ran: tags, speech, scenes
    std::vector<Annotation> annotations;

    std::vector<KeywordCount> keyword_counts() const;
    Json to_json() const;
    static AnalysisDocument from_json(const Json& j);
    static AnalysisDocument load(const fs::path& file);
    void save(const fs::path& file) const;
};

// Search-oriented text processing shared by indexing and querying:
// lowercase, split on non-alphanumerics, drop stopwords, light English stemming.
std::vector<std::string> search_terms(std::string_view text);
std::string stem(std::string_view word);

}  // namespace emai
