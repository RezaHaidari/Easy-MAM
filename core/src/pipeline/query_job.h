#pragma once

#include "common/cancel.h"
#include "pipeline/context.h"
#include "pipeline/events.h"

namespace emai {

// Search an indexed video for a free-text concept:
// text embedding -> per-frame scores -> smoothing/segmentation -> (optional)
// VLM verification of the best candidates, streamed progressively.
//
// Request: {"video": "<path>", "query": "riding a bicycle", "verify": true}
// Events:  progress, scores, segments (candidates), segment (verified/rejected), warning
// Returns the payload of the "done" event.
Json run_query_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel);

}  // namespace emai
