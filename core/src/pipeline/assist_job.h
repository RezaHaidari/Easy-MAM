#pragma once

#include <memory>
#include <vector>

#include "common/cancel.h"
#include "pipeline/context.h"
#include "pipeline/events.h"

namespace emai {

// The assistant's requests (emai_generate, emai_transcribe): short, interactive jobs on a
// lane of their own, using the configured vision-language and speech models.

// Free-form generation with the language model.
// Request: {"prompt", "system", "history": [{"role", "content"}], "image": "<path>", "json",
//           "schema", "grammar", "max_tokens", "temperature", "top_p", "top_k", "repeat_penalty",
//           "seed", "think", "image_max_side", "model": <model folder or spec; default models.verifier>}
// Events:  progress (loading_generator, generating), text {"text": <next piece>}
// Result:  {"text", "tokens", "prompt_tokens", "finish": "stop|length", "model"}
Json run_generate_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel);

// Speech to text with the transcriber model, from `pcm` (16 kHz mono) or the file in
// request "audio" (any audio or video file).
// Request: {"audio": "<path>", "language": "auto|<code>"}
// Events:  progress (audio, loading_transcriber, speech)
// Result:  {"segments": [{"start", "end", "text"}], "language", "duration_sec", "model"}
Json run_transcribe_job(const Json& request, const std::vector<float>& pcm, const JobContext& ctx,
                        const EventSink& emit, const CancelToken& cancel);

}  // namespace emai
