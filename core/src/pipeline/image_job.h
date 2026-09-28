#pragma once

#include "common/cancel.h"
#include "pipeline/context.h"
#include "pipeline/events.h"

namespace emai {

// Analyses a still image:
//   embed    - frame-encoder embedding (visual search, like one video frame)
//   tags     - the tag vocabulary scored on the image
//   describe - the vision-language model writes the full description and, unless the
//              depth is quick, lists every notable object with a box
//   masks    - the segmenter cuts each object's exact outline (run-length mask)
//
// Request: {"image": "<path>", "depth": "quick|standard|deep", "force": false}
// Events:  progress (decoding, embedding, tags, loading_describer, describing,
//          loading_segmenter, masking), annotation, warning
// Results go to <cache>/<fingerprint>/ like a video's (video.json with info.is_image,
// the one-row embedding index and analysis.json); objects are "object" annotations
// with data {box: [x0, y0, x1, y1] (0..1), mask: {width, height, rle, score}}.
Json run_image_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel);

}  // namespace emai
