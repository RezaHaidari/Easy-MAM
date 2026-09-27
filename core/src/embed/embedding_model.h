#pragma once

#include <string>
#include <vector>

#include "common/image.h"
#include "common/matrix.h"
#include "config/json_util.h"

namespace emai {

// How raw cosine similarities are turned into per-frame probabilities.
struct Calibration {
    enum class Type { Sigmoid, Softmax, Raw };
    Type type = Type::Sigmoid;
    float slope = 40.0f;         // sigmoid: p = 1 / (1 + exp(-slope * (margin - center)))
    float center = 0.02f;
    float temperature = 0.01f;   // softmax over [concept, background...] with logits = sim / temperature

    static Calibration from_json(const Json& j);
    Json to_json() const;
};

struct EmbeddingModelInfo {
    std::string id;
    int dim = 0;
    std::vector<std::string> prompt_templates{"{}"};
    Calibration calibration;
};

// A dual image/text encoder (CLIP, SigLIP, PE, MobileCLIP ...). Outputs are
// L2-normalized so dot products are cosine similarities. Implementations must
// allow concurrent calls.
class IEmbeddingModel {
public:
    virtual ~IEmbeddingModel() = default;
    virtual const EmbeddingModelInfo& info() const = 0;
    virtual int batch_size() const = 0;
    virtual Matrix encode_images(const std::vector<const ImageRGB8*>& images) = 0;
    virtual Matrix encode_texts(const std::vector<std::string>& texts) = 0;
    // Drop working state that is rebuilt on demand (e.g. ONNX sessions). Returns true
    // when something was released.
    virtual bool release_buffers() { return false; }
};

// What model.json says about an encoder, without loading it: prompt templates,
// calibration and (when given) the embedding size.
EmbeddingModelInfo embedding_info_from_params(const std::string& id, const Json& params);

}  // namespace emai
