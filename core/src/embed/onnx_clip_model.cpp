#include "embed/onnx_clip_model.h"

#include <algorithm>

#include "common/error.h"
#include "common/log.h"
#include "common/strings.h"
#include "registry/registry.h"
#include "tokenize/unicode.h"

namespace emai {
namespace {

std::string pick_name(const std::vector<std::string>& available, const std::string& wanted, const char* what,
                      const std::string& model_id) {
    if (std::find(available.begin(), available.end(), wanted) != available.end()) return wanted;
    std::string list;
    for (const auto& n : available) list += (list.empty() ? "" : ", ") + n;
    throw Error(ErrorCode::Model, "model '" + model_id + "': " + what + " '" + wanted + "' not found (available: " + list + ")");
}

std::array<float, 3> vec3(const Json& j, const char* key, std::array<float, 3> fallback) {
    const auto v = get_or<std::vector<float>>(j, key, {fallback[0], fallback[1], fallback[2]});
    if (v.size() != 3) throw Error(ErrorCode::InvalidArgument, std::string("image.") + key + " must have 3 values");
    return {v[0], v[1], v[2]};
}

bool first_dim_fixed_to_one(Ort::Session& s, size_t input_index) {
    const auto shape = s.GetInputTypeInfo(input_index).GetTensorTypeAndShapeInfo().GetShape();
    return !shape.empty() && shape[0] == 1;
}

size_t input_index(Ort::Session& s, const std::string& name) {
    const auto names = ort_input_names(s);
    return static_cast<size_t>(std::find(names.begin(), names.end(), name) - names.begin());
}

}  // namespace

OnnxClipModel::OnnxClipModel(const ModelSpec& spec, const RuntimeOptions& runtime, const BackendRegistry& registry) {
    const Json& p = spec.params;
    info_.id = spec.id;
    info_.dim = get_or(p, "embedding_dim", 0);
    info_.prompt_templates = get_or<std::vector<std::string>>(p, "prompt_templates", {"{}"});
    info_.calibration = Calibration::from_json(get_or<Json>(p, "calibration", Json::object()));
    batch_size_ = std::max(1, get_or(p, "batch_size", batch_size_));

    const Json img = get_or<Json>(p, "image", Json::object());
    image_size_ = get_or(img, "size", image_size_);
    const std::string resize_mode = get_or<std::string>(img, "resize", "squash");
    if (resize_mode != "squash" && resize_mode != "shortest_center_crop") {
        throw Error(ErrorCode::InvalidArgument, "image.resize must be squash|shortest_center_crop");
    }
    center_crop_ = resize_mode == "shortest_center_crop";
    mean_ = vec3(img, "mean", mean_);
    std_ = vec3(img, "std", std_);

    const Json txt = get_or<Json>(p, "text", Json::object());
    context_length_ = get_or(txt, "context_length", context_length_);
    lowercase_ = get_or(txt, "lowercase", lowercase_);

    auto image_handle = create_ort_session(spec.file("image_model", "image_encoder.onnx"), runtime);
    image_session_ = std::move(image_handle.session);
    image_provider_ = image_handle.provider;
    text_session_ = create_ort_session(spec.file("text_model", "text_encoder.onnx"), runtime).session;

    image_input_ = pick_name(ort_input_names(*image_session_), get_or<std::string>(img, "input", "pixel_values"),
                             "image input", spec.id);
    image_output_ = pick_name(ort_output_names(*image_session_), get_or<std::string>(img, "output", "image_embeds"),
                              "image output", spec.id);
    text_input_ = pick_name(ort_input_names(*text_session_), get_or<std::string>(txt, "input", "input_ids"),
                            "text input", spec.id);
    text_output_ = pick_name(ort_output_names(*text_session_), get_or<std::string>(txt, "output", "text_embeds"),
                             "text output", spec.id);
    const std::string mask = get_or<std::string>(txt, "attention_mask_input", "");
    if (!mask.empty()) text_mask_input_ = pick_name(ort_input_names(*text_session_), mask, "attention mask input", spec.id);

    const size_t ti = input_index(*text_session_, text_input_);
    text_input_type_ = text_session_->GetInputTypeInfo(ti).GetTensorTypeAndShapeInfo().GetElementType();
    image_fixed_batch_ = first_dim_fixed_to_one(*image_session_, input_index(*image_session_, image_input_));
    text_fixed_batch_ = first_dim_fixed_to_one(*text_session_, ti);

    if (info_.dim == 0) {
        const auto names = ort_output_names(*image_session_);
        const size_t oi = static_cast<size_t>(std::find(names.begin(), names.end(), image_output_) - names.begin());
        const auto shape = image_session_->GetOutputTypeInfo(oi).GetTensorTypeAndShapeInfo().GetShape();
        if (shape.size() == 2 && shape[1] > 0) info_.dim = static_cast<int>(shape[1]);
    }

    tokenizer_ = registry.create_tokenizer(get_or<Json>(p, "tokenizer", Json::object()), spec);
}

Matrix OnnxClipModel::read_output(Ort::Value& value, const std::string& name) {
    const auto info = value.GetTensorTypeAndShapeInfo();
    const auto shape = info.GetShape();
    if (shape.size() != 2) {
        throw Error(ErrorCode::Model, "output '" + name + "' must be 2-D [batch, dim], got rank " + std::to_string(shape.size()));
    }
    if (info.GetElementType() != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT) {
        throw Error(ErrorCode::Model, "output '" + name + "' must be float32");
    }
    Matrix m(static_cast<int>(shape[0]), static_cast<int>(shape[1]));
    const float* data = value.GetTensorData<float>();
    std::copy(data, data + m.data.size(), m.data.begin());
    return m;
}

Matrix OnnxClipModel::run_image_batch(const std::vector<const ImageRGB8*>& images, size_t begin, size_t end) {
    const int64_t n = static_cast<int64_t>(end - begin);
    const int64_t s = image_size_;
    std::vector<float> input(static_cast<size_t>(n * 3 * s * s));
    for (size_t i = begin; i < end; ++i) {
        const ImageRGB8& src = *images[i];
        const ImageRGB8 prepared = center_crop_ ? resize_shortest_center_crop(src, image_size_)
                                                : resize(src, image_size_, image_size_);
        to_chw_normalized(prepared, mean_, std_, input.data() + (i - begin) * static_cast<size_t>(3 * s * s));
    }
    const std::array<int64_t, 4> shape{n, 3, s, s};
    const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    Ort::Value tensor = Ort::Value::CreateTensor<float>(mem, input.data(), input.size(), shape.data(), shape.size());
    const char* in_names[] = {image_input_.c_str()};
    const char* out_names[] = {image_output_.c_str()};
    auto outputs = image_session_->Run(Ort::RunOptions{nullptr}, in_names, &tensor, 1, out_names, 1);
    return read_output(outputs[0], image_output_);
}

Matrix OnnxClipModel::encode_images(const std::vector<const ImageRGB8*>& images) {
    Matrix out;
    const size_t step = image_fixed_batch_ ? 1 : static_cast<size_t>(batch_size_);
    for (size_t b = 0; b < images.size(); b += step) {
        out.append_rows(run_image_batch(images, b, std::min(images.size(), b + step)));
    }
    l2_normalize_rows(out);
    return out;
}

Matrix OnnxClipModel::run_text_batch(const std::vector<std::vector<int64_t>>& ids, size_t begin, size_t end) {
    const int64_t n = static_cast<int64_t>(end - begin);
    const int64_t len = context_length_;
    std::vector<int64_t> tokens(static_cast<size_t>(n * len), tokenizer_->pad_id());
    std::vector<int64_t> mask(static_cast<size_t>(n * len), 0);
    for (size_t i = begin; i < end; ++i) {
        const auto& row = ids[i];
        for (size_t k = 0; k < row.size() && static_cast<int64_t>(k) < len; ++k) {
            tokens[(i - begin) * static_cast<size_t>(len) + k] = row[k];
            mask[(i - begin) * static_cast<size_t>(len) + k] = 1;
        }
    }
    const std::array<int64_t, 2> shape{n, len};
    const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    std::vector<int32_t> tokens32, mask32;
    std::vector<Ort::Value> inputs;
    std::vector<const char*> in_names{text_input_.c_str()};
    const bool as_int32 = text_input_type_ == ONNX_TENSOR_ELEMENT_DATA_TYPE_INT32;
    if (as_int32) {
        tokens32.assign(tokens.begin(), tokens.end());
        mask32.assign(mask.begin(), mask.end());
        inputs.push_back(Ort::Value::CreateTensor<int32_t>(mem, tokens32.data(), tokens32.size(), shape.data(), 2));
    } else {
        inputs.push_back(Ort::Value::CreateTensor<int64_t>(mem, tokens.data(), tokens.size(), shape.data(), 2));
    }
    if (!text_mask_input_.empty()) {
        in_names.push_back(text_mask_input_.c_str());
        if (as_int32) {
            inputs.push_back(Ort::Value::CreateTensor<int32_t>(mem, mask32.data(), mask32.size(), shape.data(), 2));
        } else {
            inputs.push_back(Ort::Value::CreateTensor<int64_t>(mem, mask.data(), mask.size(), shape.data(), 2));
        }
    }
    const char* out_names[] = {text_output_.c_str()};
    auto outputs = text_session_->Run(Ort::RunOptions{nullptr}, in_names.data(), inputs.data(), inputs.size(),
                                      out_names, 1);
    return read_output(outputs[0], text_output_);
}

Matrix OnnxClipModel::encode_texts(const std::vector<std::string>& texts) {
    std::vector<std::vector<int64_t>> ids;
    ids.reserve(texts.size());
    for (const std::string& t : texts) ids.push_back(tokenizer_->encode(lowercase_ ? unicode::lower_utf8(t) : t, context_length_));
    Matrix out;
    const size_t step = text_fixed_batch_ ? 1 : static_cast<size_t>(batch_size_);
    for (size_t b = 0; b < ids.size(); b += step) out.append_rows(run_text_batch(ids, b, std::min(ids.size(), b + step)));
    l2_normalize_rows(out);
    return out;
}

}  // namespace emai
