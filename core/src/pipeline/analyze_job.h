#pragma once

#include <optional>
#include <string>

#include "analysis/vocabulary.h"
#include "common/cancel.h"
#include "common/matrix.h"
#include "pipeline/context.h"
#include "pipeline/events.h"

namespace emai {

// "Describe everything": extract a searchable, time-coded script of an indexed video.
//   tags   - the frame encoder scans a vocabulary of activities, sports, animals,
//            objects, scenes and content-safety concepts (cheap, uses the index)
//   speech - audio track -> transcriber (whisper.cpp)
//   scenes - each window (shot or chunk, sized by depth) -> vision-language model ->
//            structured description: summary, actions, people, animals, objects,
//            on-screen text, sport, teams, score, safety flags, tags
//
// Request: {"video": "<path>", "depth": "quick|standard|deep",
//           "stages": ["tags", "speech", "scenes"], "language": "auto"}
// Events:  progress, annotation, warning
// Results are stored in <cache>/<fingerprint>/analysis.json; stages that are not
// run keep their previous annotations. A cancelled job keeps what it finished.
Json run_analyze_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel);

// The tag vocabulary and one concept vector per entry (from the text-embedding cache,
// so usually without loading the encoder). nullopt with the reason when unavailable.
struct TagConcepts {
    Vocabulary vocab;
    Matrix concepts;  // one L2-normalized row per vocabulary entry
};
std::optional<TagConcepts> load_tag_concepts(const JobContext& ctx, std::string& why_not);

// The stored analysis of the media with cache key `key`, or null when it was never analyzed.
Json load_analysis(const fs::path& cache_dir, const std::string& key);

}  // namespace emai
