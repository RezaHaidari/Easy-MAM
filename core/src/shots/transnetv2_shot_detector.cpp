#include "shots/transnetv2_shot_detector.h"

#include <algorithm>
#include <array>
#include <cmath>

#include "common/error.h"

namespace emai {
namespace {
constexpr int kW = 48, kH = 27, kWindow = 100, kStride = 50, kPad = 25;
constexpr size_t kFrameBytes = static_cast<size_t>(kW) * kH * 3;
}  // namespace

TransNetV2ShotDetector::TransNetV2ShotDetector(const ModelSpec& spec, const RuntimeOptions& runtime) {
    const Json& p = spec.params;
    threshold_ = get_or(p, "threshold", threshold_);
    min_shot_sec_ = get_or(p, "min_shot_sec", min_shot_sec_);
    fps_ = get_or(p, "fps", fps_);
    output_is_logits_ = get_or(p, "output_is_logits", output_is_logits_);
    session_ = create_ort_session(spec.file("model", "transnetv2.onnx"), runtime).session;
    input_name_ = get_or<std::string>(p, "input", ort_input_names(*session_).at(0));
    output_name_ = get_or<std::string>(p, "output", ort_output_names(*session_).at(0));
}

StreamSpec TransNetV2ShotDetector::input_spec() const {
    StreamSpec s;
    s.fps = fps_;
    s.exact_width = kW;
    s.exact_height = kH;
    return s;
}

void TransNetV2ShotDetector::begin(const VideoInfo&) {
    frames_.clear();
    times_.clear();
}

void TransNetV2ShotDetector::push(const Frame& frame) {
    if (frame.image.width != kW || frame.image.height != kH) {
        const ImageRGB8 r = resize(frame.image, kW, kH);
        frames_.insert(frames_.end(), r.pixels.begin(), r.pixels.end());
    } else {
        frames_.insert(frames_.end(), frame.image.pixels.begin(), frame.image.pixels.end());
    }
    times_.push_back(frame.time_sec);
}

std::vector<double> TransNetV2ShotDetector::finish() {
    const size_t n = times_.size();
    if (n < 2) return {};
    // Pad like the reference implementation: 25 copies of the first frame, and the
    // last frame repeated until the total length is a multiple of the stride.
    const size_t tail = kPad + kStride - (n % kStride == 0 ? kStride : n % kStride);
    std::vector<const uint8_t*> seq;
    seq.reserve(n + kPad + tail);
    for (int i = 0; i < kPad; ++i) seq.push_back(frames_.data());
    for (size_t i = 0; i < n; ++i) seq.push_back(frames_.data() + i * kFrameBytes);
    for (size_t i = 0; i < tail; ++i) seq.push_back(frames_.data() + (n - 1) * kFrameBytes);

    std::vector<float> probs;
    probs.reserve(n);
    std::vector<float> input(static_cast<size_t>(kWindow) * kFrameBytes);
    const std::array<int64_t, 5> shape{1, kWindow, kH, kW, 3};
    const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    for (size_t start = 0; start + kWindow <= seq.size() && probs.size() < n; start += kStride) {
        for (int f = 0; f < kWindow; ++f) {
            const uint8_t* src = seq[start + static_cast<size_t>(f)];
            std::transform(src, src + kFrameBytes, input.begin() + static_cast<std::ptrdiff_t>(f * kFrameBytes),
                           [](uint8_t v) { return static_cast<float>(v); });
        }
        Ort::Value tensor = Ort::Value::CreateTensor<float>(mem, input.data(), input.size(), shape.data(), shape.size());
        const char* in_names[] = {input_name_.c_str()};
        const char* out_names[] = {output_name_.c_str()};
        auto out = session_->Run(Ort::RunOptions{nullptr}, in_names, &tensor, 1, out_names, 1);
        const float* pred = out[0].GetTensorData<float>();
        for (int f = kPad; f < kPad + kStride && probs.size() < n; ++f) {
            float v = pred[f];
            if (output_is_logits_) v = 1.0f / (1.0f + std::exp(-v));
            probs.push_back(v);
        }
    }
    return predictions_to_cuts(probs, times_, threshold_, min_shot_sec_);
}

std::vector<double> TransNetV2ShotDetector::predictions_to_cuts(const std::vector<float>& probs,
                                                                const std::vector<double>& times, float threshold,
                                                                double min_shot_sec) {
    std::vector<double> cuts;
    const size_t n = std::min(probs.size(), times.size());
    bool in_transition = false;
    double last = 0.0;
    for (size_t i = 0; i < n; ++i) {
        const bool t = probs[i] > threshold;
        // A new shot starts at the first frame after a transition run (reference behaviour).
        if (in_transition && !t && times[i] - last >= min_shot_sec) {
            cuts.push_back(times[i]);
            last = times[i];
        }
        in_transition = t;
    }
    return cuts;
}

}  // namespace emai
