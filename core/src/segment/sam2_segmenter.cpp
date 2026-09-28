#include "segment/sam2_segmenter.h"

#include <algorithm>
#include <cmath>

#include "common/error.h"
#include "common/log.h"

namespace emai {
namespace {

std::array<float, 3> vec3(const Json& p, const char* key, std::array<float, 3> fallback) {
    const auto v = get_or<std::vector<float>>(p, key, {fallback[0], fallback[1], fallback[2]});
    if (v.size() != 3) throw Error(ErrorCode::InvalidArgument, std::string(key) + " must have 3 values");
    return {v[0], v[1], v[2]};
}

bool has_name(const std::vector<std::string>& names, const std::string& n) {
    return std::find(names.begin(), names.end(), n) != names.end();
}

}  // namespace

Sam2Segmenter::Sam2Segmenter(const ModelSpec& spec, const RuntimeOptions& runtime) : spec_(spec), runtime_(runtime) {
    const Json& p = spec.params;
    size_ = get_or(p, "image_size", size_);
    mean_ = vec3(p, "mean", mean_);
    std_ = vec3(p, "std", std_);
    encoder_input_ = get_or(p, "encoder_input", encoder_input_);
    embeddings_ = get_or(p, "embeddings", embeddings_);
    points_input_ = get_or(p, "points_input", points_input_);
    labels_input_ = get_or(p, "labels_input", labels_input_);
    boxes_input_ = get_or(p, "boxes_input", boxes_input_);
    iou_output_ = get_or(p, "iou_output", iou_output_);
    masks_output_ = get_or(p, "masks_output", masks_output_);
    object_output_ = get_or(p, "object_output", object_output_);
    for (const char* key : {"encoder_model", "decoder_model"}) {
        const fs::path f = spec.file(key, key[0] == 'e' ? "vision_encoder.onnx" : "prompt_encoder_mask_decoder.onnx");
        if (!fs::exists(f)) throw Error(ErrorCode::NotFound, "ONNX model not found: " + path_to_utf8(f));
    }
}

void Sam2Segmenter::ensure_sessions() {
    if (!encoder_) {
        const OrtProbe probe = [this](Ort::Session& s) {
            std::vector<float> data(static_cast<size_t>(3) * size_ * size_, 0.0f);
            const std::array<int64_t, 4> shape{1, 3, size_, size_};
            const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
            Ort::Value t = Ort::Value::CreateTensor<float>(mem, data.data(), data.size(), shape.data(), shape.size());
            const char* in[] = {encoder_input_.c_str()};
            std::vector<const char*> out;
            for (const auto& n : embeddings_) out.push_back(n.c_str());
            s.Run(Ort::RunOptions{nullptr}, in, &t, 1, out.data(), out.size());
        };
        encoder_ = create_ort_session(spec_.file("encoder_model", "vision_encoder.onnx"), runtime_, probe).session;
        const auto outs = ort_output_names(*encoder_);
        for (const auto& n : embeddings_) {
            if (!has_name(outs, n)) throw Error(ErrorCode::Model, "segmenter '" + spec_.id + "': encoder has no output '" + n + "'");
        }
    }
    if (!decoder_) {
        // Timing probe: one box on zero features (shapes from the graph's own inputs).
        const OrtProbe probe = [this](Ort::Session& s) {
            const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
            const auto names = ort_input_names(s);
            std::vector<std::vector<float>> buffers;
            std::vector<int64_t> labels{-1};
            std::vector<Ort::Value> values;
            std::vector<const char*> in;
            for (size_t i = 0; i < names.size(); ++i) {
                auto shape = s.GetInputTypeInfo(i).GetTensorTypeAndShapeInfo().GetShape();
                for (auto& d : shape) d = d > 0 ? d : 1;
                size_t count = 1;
                for (auto d : shape) count *= static_cast<size_t>(d);
                if (names[i] == labels_input_) {
                    labels.assign(count, -1);
                    values.push_back(Ort::Value::CreateTensor<int64_t>(mem, labels.data(), count, shape.data(), shape.size()));
                } else {
                    buffers.emplace_back(count, names[i] == boxes_input_ ? 100.0f : 0.0f);
                    if (names[i] == boxes_input_ && count >= 4) buffers.back()[2] = buffers.back()[3] = 400.0f;
                    values.push_back(
                        Ort::Value::CreateTensor<float>(mem, buffers.back().data(), count, shape.data(), shape.size()));
                }
                in.push_back(names[i].c_str());
            }
            const char* out[] = {masks_output_.c_str()};
            s.Run(Ort::RunOptions{nullptr}, in.data(), values.data(), values.size(), out, 1);
        };
        decoder_ = create_ort_session(spec_.file("decoder_model", "prompt_encoder_mask_decoder.onnx"), runtime_, probe)
                       .session;
        const auto ins = ort_input_names(*decoder_);
        for (const auto& n : {points_input_, labels_input_, boxes_input_}) {
            if (!has_name(ins, n)) throw Error(ErrorCode::Model, "segmenter '" + spec_.id + "': decoder has no input '" + n + "'");
        }
    }
}

bool Sam2Segmenter::release_buffers() {
    std::lock_guard lock(mutex_);
    const bool had = encoder_ || decoder_;
    encoder_.reset();
    decoder_.reset();
    return had;
}

std::vector<ObjectMask> Sam2Segmenter::segment(const ImageRGB8& image, const std::vector<Box>& boxes, int max_side,
                                               const CancelToken& cancel) {
    std::vector<ObjectMask> result(boxes.size());
    if (boxes.empty() || image.empty()) return result;
    std::lock_guard lock(mutex_);
    ensure_sessions();
    const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);

    // ---- encode the image once (SAM 2 resizes to a square, no padding) ----------------------
    const ImageRGB8 square = resize(image, size_, size_);
    std::vector<float> pixels(static_cast<size_t>(3) * size_ * size_);
    to_chw_normalized(square, mean_, std_, pixels.data());
    const std::array<int64_t, 4> pshape{1, 3, size_, size_};
    Ort::Value pixel_tensor = Ort::Value::CreateTensor<float>(mem, pixels.data(), pixels.size(), pshape.data(), 4);
    const char* enc_in[] = {encoder_input_.c_str()};
    std::vector<const char*> emb_names;
    for (const auto& n : embeddings_) emb_names.push_back(n.c_str());
    std::vector<Ort::Value> embeddings =
        encoder_->Run(Ort::RunOptions{nullptr}, enc_in, &pixel_tensor, 1, emb_names.data(), emb_names.size());
    cancel.throw_if_cancelled();

    // ---- decode each box (the export takes one prompt at a time) -------------------------------
    // The features are passed as non-owning views, so they are not copied for every box.
    std::vector<std::vector<int64_t>> emb_shapes;
    for (auto& e : embeddings) emb_shapes.push_back(e.GetTensorTypeAndShapeInfo().GetShape());
    const auto decoder_outs = ort_output_names(*decoder_);
    const bool has_object = has_name(decoder_outs, object_output_);
    std::vector<const char*> out_names{iou_output_.c_str(), masks_output_.c_str()};
    if (has_object) out_names.push_back(object_output_.c_str());
    const auto [out_w, out_h] = fit_size(image.width, image.height, std::max(16, max_side));

    for (size_t i = 0; i < boxes.size(); ++i) {
        cancel.throw_if_cancelled();
        const Box& b = boxes[i];
        std::vector<float> box_data;
        for (float v : {b.x0, b.y0, b.x1, b.y1}) box_data.push_back(std::clamp(v, 0.0f, 1.0f) * static_cast<float>(size_));
        // No point prompt: one padding point (label -1), as the export requires the input.
        std::vector<float> points{0.0f, 0.0f};
        std::vector<int64_t> labels{-1};
        const std::array<int64_t, 3> bshape{1, 1, 4};
        const std::array<int64_t, 4> ptshape{1, 1, 1, 2};
        const std::array<int64_t, 3> lshape{1, 1, 1};
        std::vector<Ort::Value> inputs;
        std::vector<const char*> in_names;
        inputs.push_back(Ort::Value::CreateTensor<float>(mem, points.data(), points.size(), ptshape.data(), 4));
        in_names.push_back(points_input_.c_str());
        inputs.push_back(Ort::Value::CreateTensor<int64_t>(mem, labels.data(), labels.size(), lshape.data(), 3));
        in_names.push_back(labels_input_.c_str());
        inputs.push_back(Ort::Value::CreateTensor<float>(mem, box_data.data(), box_data.size(), bshape.data(), 3));
        in_names.push_back(boxes_input_.c_str());
        for (size_t e = 0; e < embeddings.size(); ++e) {
            const auto& shape = emb_shapes[e];
            size_t count = 1;
            for (auto d : shape) count *= static_cast<size_t>(d);
            inputs.push_back(Ort::Value::CreateTensor<float>(mem, embeddings[e].GetTensorMutableData<float>(), count,
                                                             shape.data(), shape.size()));
            in_names.push_back(embeddings_[e].c_str());
        }
        auto outputs = decoder_->Run(Ort::RunOptions{nullptr}, in_names.data(), inputs.data(), inputs.size(),
                                     out_names.data(), out_names.size());

        // ---- the best of the candidate masks, upsampled, kept near its box --------------------
        const auto mshape = outputs[1].GetTensorTypeAndShapeInfo().GetShape();  // [1, 1, k, h, w]
        if (mshape.size() != 5) throw Error(ErrorCode::Model, "segmenter: unexpected mask output shape");
        const int64_t k = mshape[2], mh = mshape[3], mw = mshape[4];
        const float* iou_scores = outputs[0].GetTensorData<float>();
        const float* masks = outputs[1].GetTensorData<float>();
        int64_t best = 0;
        for (int64_t j = 1; j < k; ++j) {
            if (iou_scores[j] > iou_scores[best]) best = j;
        }
        ObjectMask& m = result[i];
        m.width = out_w;
        m.height = out_h;
        m.score = std::clamp(iou_scores[best], 0.0f, 1.0f);
        std::vector<uint8_t> bits(static_cast<size_t>(out_w) * out_h, 0);
        // SAM 2 also says whether the object is there at all.
        const bool present = !has_object || outputs[2].GetTensorData<float>()[0] > 0.0f;
        if (present) {
            const float* logits = masks + best * mh * mw;
            const float pad_x = (b.x1 - b.x0) * 0.08f + 2.0f / out_w, pad_y = (b.y1 - b.y0) * 0.08f + 2.0f / out_h;
            const int x_lo = std::max(0, static_cast<int>((b.x0 - pad_x) * out_w));
            const int x_hi = std::min(out_w, static_cast<int>(std::ceil((b.x1 + pad_x) * out_w)));
            const int y_lo = std::max(0, static_cast<int>((b.y0 - pad_y) * out_h));
            const int y_hi = std::min(out_h, static_cast<int>(std::ceil((b.y1 + pad_y) * out_h)));
            for (int y = y_lo; y < y_hi; ++y) {
                const float v = std::clamp((y + 0.5f) * mh / out_h - 0.5f, 0.0f, static_cast<float>(mh - 1));
                const int v0 = static_cast<int>(v), v1 = std::min<int>(v0 + 1, static_cast<int>(mh - 1));
                const float fv = v - v0;
                for (int x = x_lo; x < x_hi; ++x) {
                    const float u = std::clamp((x + 0.5f) * mw / out_w - 0.5f, 0.0f, static_cast<float>(mw - 1));
                    const int u0 = static_cast<int>(u), u1 = std::min<int>(u0 + 1, static_cast<int>(mw - 1));
                    const float fu = u - u0;
                    const float top = logits[v0 * mw + u0] * (1 - fu) + logits[v0 * mw + u1] * fu;
                    const float bottom = logits[v1 * mw + u0] * (1 - fu) + logits[v1 * mw + u1] * fu;
                    if (top * (1 - fv) + bottom * fv > 0.0f) bits[static_cast<size_t>(y) * out_w + x] = 1;
                }
            }
            // Thresholding the upsampled low-resolution logits leaves stray dots and pinholes
            // where they hover around zero: two passes of a 3x3 majority vote clean them up.
            for (int pass = 0; pass < 2; ++pass) {
                std::vector<uint8_t> next = bits;
                for (int y = std::max(1, y_lo); y < std::min(out_h - 1, y_hi); ++y) {
                    for (int x = std::max(1, x_lo); x < std::min(out_w - 1, x_hi); ++x) {
                        int votes = 0;
                        for (int dy = -1; dy <= 1; ++dy) {
                            const uint8_t* row = bits.data() + static_cast<size_t>(y + dy) * out_w + x - 1;
                            votes += row[0] + row[1] + row[2];
                        }
                        next[static_cast<size_t>(y) * out_w + x] = votes >= 5 ? 1 : 0;
                    }
                }
                bits.swap(next);
            }
        }
        m.rle = rle_encode(bits);
    }
    return result;
}

}  // namespace emai
