#pragma once

#include <memory>
#include <string>
#include <vector>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "embed/ort_env.h"
#include "shots/shot_detector.h"

namespace emai {

// TransNetV2 (Souček & Lokoč) exported to ONNX by tools/export/export_transnetv2.py.
// Input: float32 [1, 100, 27, 48, 3] RGB 0..255; output: per-frame transition
// probability [1, 100, 1] (or logits when params.output_is_logits = true).
class TransNetV2ShotDetector final : public IShotDetector {
public:
    TransNetV2ShotDetector(const ModelSpec& spec, const RuntimeOptions& runtime);

    StreamSpec input_spec() const override;
    void begin(const VideoInfo& info) override;
    void push(const Frame& frame) override;
    std::vector<double> finish() override;

    // Convert per-frame transition probabilities into cut times (exposed for tests).
    static std::vector<double> predictions_to_cuts(const std::vector<float>& probs, const std::vector<double>& times,
                                                   float threshold, double min_shot_sec);

private:
    std::unique_ptr<Ort::Session> session_;
    std::string input_name_, output_name_;
    float threshold_ = 0.5f;
    double min_shot_sec_ = 0.5;
    double fps_ = 25.0;
    bool output_is_logits_ = false;
    std::vector<uint8_t> frames_;  // 27 * 48 * 3 bytes per frame
    std::vector<double> times_;
};

}  // namespace emai
