#pragma once

#include <array>
#include <memory>
#include <string>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "embed/embedding_model.h"
#include "embed/ort_env.h"
#include "tokenize/tokenizer.h"

namespace emai {

class BackendRegistry;

// Generic CLIP-style dual encoder backed by two ONNX graphs (image + text).
// Everything model-specific comes from model.json params:
//   image_model, text_model, embedding_dim, batch_size,
//   image {size, resize: squash|shortest_center_crop, mean, std, input, output},
//   text {input, output, attention_mask_input, context_length, lowercase},
//   tokenizer {type, ...}, calibration {...}, prompt_templates [...]
class OnnxClipModel final : public IEmbeddingModel {
public:
    OnnxClipModel(const ModelSpec& spec, const RuntimeOptions& runtime, const BackendRegistry& registry);

    const EmbeddingModelInfo& info() const override { return info_; }
    int batch_size() const override { return batch_size_; }
    Matrix encode_images(const std::vector<const ImageRGB8*>& images) override;
    Matrix encode_texts(const std::vector<std::string>& texts) override;

    const std::string& image_provider() const { return image_provider_; }

private:
    Matrix run_image_batch(const std::vector<const ImageRGB8*>& images, size_t begin, size_t end);
    Matrix run_text_batch(const std::vector<std::vector<int64_t>>& ids, size_t begin, size_t end);
    static Matrix read_output(Ort::Value& value, const std::string& name);

    EmbeddingModelInfo info_;
    int batch_size_ = 16;
    bool image_fixed_batch_ = false;
    bool text_fixed_batch_ = false;

    int image_size_ = 224;
    bool center_crop_ = false;
    std::array<float, 3> mean_{0.5f, 0.5f, 0.5f};
    std::array<float, 3> std_{0.5f, 0.5f, 0.5f};
    std::string image_input_, image_output_;

    std::string text_input_, text_output_, text_mask_input_;
    ONNXTensorElementDataType text_input_type_ = ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64;
    int context_length_ = 77;
    bool lowercase_ = true;

    std::unique_ptr<Ort::Session> image_session_;
    std::unique_ptr<Ort::Session> text_session_;
    std::string image_provider_;
    std::unique_ptr<ITokenizer> tokenizer_;
};

}  // namespace emai
