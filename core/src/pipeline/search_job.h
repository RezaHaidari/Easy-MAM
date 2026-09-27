#pragma once

#include "common/cancel.h"
#include "pipeline/context.h"
#include "pipeline/events.h"

namespace emai {

// Library-wide hybrid search.
//   lexical: BM25 over every annotation (scene descriptions, transcript, tags,
//            safety flags, on-screen text), stemmed, with query-term coverage
//            and exact-phrase boosts
//   visual:  the frame-embedding cascade (query -> per-frame probabilities ->
//            smoothing -> segments) on each video's index, for moments nobody described
// Both are fused per moment (noisy-or) and overlapping moments are folded
// together (temporal non-maximum suppression).
//
// Request: {"query": "horse running", "videos": ["<path>", ...] (default: every
//           analyzed or indexed video in the cache), "kinds": ["scene", "speech",
//           "tag", "safety"], "visual": true, "limit": 100, "min_score": 0.05}
// Returns: {"query", "terms", "hits": [{"video", "start", "end", "score",
//           "sources", "title", "matches": [...]}], "videos_searched"}
Json run_search_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel);

}  // namespace emai
