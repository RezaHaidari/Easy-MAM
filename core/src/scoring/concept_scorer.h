#pragma once

#include <span>
#include <string>
#include <string_view>
#include <vector>

#include "common/matrix.h"
#include "embed/embedding_model.h"

namespace emai {

// Expand a user query into text prompts. Alternative phrasings can be given
// with '|' ("cycling | riding a bike"); every phrasing is combined with every
// prompt template of the model ("a photo of {}.").
std::vector<std::string> expand_prompts(std::string_view query, const std::vector<std::string>& templates);

// Mean of the (normalized) prompt embeddings, re-normalized.
std::vector<float> concept_vector(const Matrix& prompt_embeddings);

// Per-frame probability that the concept is present, from cosine similarities
// against the concept and a set of background prompts.
//   sigmoid: margin = sim(concept) - max(sim(background)); p = sigmoid(slope * (margin - center))
//   softmax: p = softmax([sim(concept), sim(background)...] / temperature)[0]
//   raw:     p = clamp(sim(concept), 0, 1)
std::vector<float> score_frames(const Matrix& frames, std::span<const float> concept_vec, const Matrix& background,
                                const Calibration& calibration);

}  // namespace emai
