#pragma once

#include "common/cancel.h"
#include "pipeline/context.h"
#include "pipeline/events.h"

namespace emai {

// Index a video: one decode pass feeds the frame encoder, the shot detector
// and the thumbnail writer. Results are cached per video fingerprint, so
// re-indexing is only needed when the encoder or sampling rate changes.
//
// Request: {"video": "<path>", "force": false}
// Returns the payload of the "done" event.
Json run_index_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel);

}  // namespace emai
