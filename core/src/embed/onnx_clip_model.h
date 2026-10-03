#pragma once

#include <array>
#include <memory>
#include <mutex>
#include <shared_mutex>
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
//
// The two ONNX sessions are created the first time they are needed (indexing only
// needs the image graph, searching only the text graph) and released when idle.
class OnnxClipModel final : public IEmbeddingModel {
public:
    OnnxClipModel(const ModelSpec& spec, const RuntimeOptions& runtime, const BackendRegistry& registry);

    const EmbeddingModelInfo& info() const override { return info_; }
    int batch_size() const override { return batch_size_; }
    Matrix encode_images(const std::vector<const ImageRGB8*>& images) override;
    Matrix encode_texts(const std::vector<std::string>& texts) override;
    bool release_buffers() override;

    const std::string& image_provider();

    // The text graph that will be used: the half-precision copy
    // ("text_encoder.fp16.onnx", or params.text_model_fp16) when it exists and
    // near-lossless mode is on, otherwise params.text_model.
    static fs::path text_model_file(const ModelSpec& spec, const RuntimeOptions& runtime);

private:
    void ensure_image();  // caller holds image_mutex_ exclusively
    void ensure_text();   // caller holds text_mutex_ exclusively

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

    ModelSpec spec_;
    RuntimeOptions runtime_;
    std::string wanted_image_input_, wanted_image_output_;
    std::string wanted_text_input_, wanted_text_output_, wanted_text_mask_;

    // Runs hold one shared; creating or releasing that session holds it exclusively. One per
    // graph, so a search's query never waits for a long run of frame encoding.
    std::shared_mutex image_mutex_;
    std::shared_mutex text_mutex_;
    std::unique_ptr<Ort::Session> image_session_;
    std::unique_ptr<Ort::Session> text_session_;
    std::string image_provider_;
    std::unique_ptr<ITokenizer> tokenizer_;
};

}  // namespace emai
