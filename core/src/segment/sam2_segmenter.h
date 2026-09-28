#pragma once

#include <array>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "embed/ort_env.h"
#include "segment/segmenter.h"

namespace emai {

// SAM 2 / 2.1 promptable segmentation on ONNX Runtime (onnx-community / transformers
// export: an image encoder and a prompt-encoder + mask-decoder graph). The image is
// encoded once; every box is decoded in the same call.
//
// params: encoder_model, decoder_model, image_size, mean, std, encoder_input,
//         embeddings [names shared by both graphs], points_input, labels_input,
//         boxes_input, iou_output, masks_output, object_output
class Sam2Segmenter final : public ISegmenter {
public:
    Sam2Segmenter(const ModelSpec& spec, const RuntimeOptions& runtime);

    std::string id() const override { return spec_.id; }
    std::vector<ObjectMask> segment(const ImageRGB8& image, const std::vector<Box>& boxes, int max_side,
                                    const CancelToken& cancel) override;
    // Drops both sessions; they are created again on the next image.
    bool release_buffers() override;

private:
    void ensure_sessions();  // caller holds mutex_

    ModelSpec spec_;
    RuntimeOptions runtime_;
    int size_ = 1024;
    std::array<float, 3> mean_{0.485f, 0.456f, 0.406f};
    std::array<float, 3> std_{0.229f, 0.224f, 0.225f};
    std::string encoder_input_ = "pixel_values";
    std::vector<std::string> embeddings_{"image_embeddings.0", "image_embeddings.1", "image_embeddings.2"};
    std::string points_input_ = "input_points", labels_input_ = "input_labels", boxes_input_ = "input_boxes";
    std::string iou_output_ = "iou_scores", masks_output_ = "pred_masks", object_output_ = "object_score_logits";

    std::mutex mutex_;
    std::unique_ptr<Ort::Session> encoder_;
    std::unique_ptr<Ort::Session> decoder_;
};

}  // namespace emai
