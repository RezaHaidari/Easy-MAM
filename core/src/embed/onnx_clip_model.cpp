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

EmbeddingModelInfo embedding_info_from_params(const std::string& id, const Json& p) {
    EmbeddingModelInfo info;
    info.id = id;
    info.dim = get_or(p, "embedding_dim", 0);
    info.prompt_templates = get_or<std::vector<std::string>>(p, "prompt_templates", {"{}"});
    info.calibration = Calibration::from_json(get_or<Json>(p, "calibration", Json::object()));
    return info;
}

fs::path OnnxClipModel::text_model_file(const ModelSpec& spec, const RuntimeOptions& runtime) {
    if (runtime.memory.near_lossless_enabled()) {
        try {
            const fs::path half = spec.file("text_model_fp16", "text_encoder.fp16.onnx");
            std::error_code ec;
            if (fs::exists(half, ec)) return half;
        } catch (const Error&) {
            // optional file: not installed
        }
    }
    return spec.file("text_model", "text_encoder.onnx");
}

OnnxClipModel::OnnxClipModel(const ModelSpec& spec, const RuntimeOptions& runtime, const BackendRegistry& registry)
    : spec_(spec), runtime_(runtime) {
    const Json& p = spec.params;
    info_ = embedding_info_from_params(spec.id, p);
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
    wanted_image_input_ = get_or<std::string>(img, "input", "pixel_values");
    wanted_image_output_ = get_or<std::string>(img, "output", "image_embeds");

    const Json txt = get_or<Json>(p, "text", Json::object());
    context_length_ = get_or(txt, "context_length", context_length_);
    lowercase_ = get_or(txt, "lowercase", lowercase_);
    wanted_text_input_ = get_or<std::string>(txt, "input", "input_ids");
    wanted_text_output_ = get_or<std::string>(txt, "output", "text_embeds");
    wanted_text_mask_ = get_or<std::string>(txt, "attention_mask_input", "");

    // Fail early on a broken download, without paying for the sessions yet.
    for (const fs::path& f : {spec.file("image_model", "image_encoder.onnx"), text_model_file(spec, runtime)}) {
        if (!fs::exists(f)) throw Error(ErrorCode::NotFound, "ONNX model not found: " + path_to_utf8(f));
    }
    tokenizer_ = registry.create_tokenizer(get_or<Json>(p, "tokenizer", Json::object()), spec);
}

void OnnxClipModel::ensure_image() {
    if (image_session_) return;
    // Timing probe: a batch like the ones indexing sends.
    const OrtProbe probe = [this](Ort::Session& s) {
        const std::string in = pick_name(ort_input_names(s), wanted_image_input_, "image input", spec_.id);
        const std::string out = pick_name(ort_output_names(s), wanted_image_output_, "image output", spec_.id);
        const int64_t n = first_dim_fixed_to_one(s, input_index(s, in)) ? 1 : std::min(batch_size_, 8);
        const int64_t side = image_size_;
        std::vector<float> data(static_cast<size_t>(n * 3 * side * side), 0.0f);
        const std::array<int64_t, 4> shape{n, 3, side, side};
        const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
        Ort::Value t = Ort::Value::CreateTensor<float>(mem, data.data(), data.size(), shape.data(), shape.size());
        const char* in_names[] = {in.c_str()};
        const char* out_names[] = {out.c_str()};
        s.Run(Ort::RunOptions{nullptr}, in_names, &t, 1, out_names, 1);
    };
    auto handle = create_ort_session(spec_.file("image_model", "image_encoder.onnx"), runtime_, probe);
    image_session_ = std::move(handle.session);
    image_provider_ = handle.provider;
    image_input_ = pick_name(ort_input_names(*image_session_), wanted_image_input_, "image input", spec_.id);
    image_output_ = pick_name(ort_output_names(*image_session_), wanted_image_output_, "image output", spec_.id);
    image_fixed_batch_ = first_dim_fixed_to_one(*image_session_, input_index(*image_session_, image_input_));
    if (info_.dim == 0) {
        const auto names = ort_output_names(*image_session_);
        const size_t oi = static_cast<size_t>(std::find(names.begin(), names.end(), image_output_) - names.begin());
        const auto shape = image_session_->GetOutputTypeInfo(oi).GetTensorTypeAndShapeInfo().GetShape();
        if (shape.size() == 2 && shape[1] > 0) info_.dim = static_cast<int>(shape[1]);
    }
}

void OnnxClipModel::ensure_text() {
    if (text_session_) return;
    const fs::path file = text_model_file(spec_, runtime_);
    const fs::path full = spec_.file("text_model", "text_encoder.onnx");
    // Timing probe: a batch of prompt-length token sequences.
    const OrtProbe probe = [this](Ort::Session& s) {
        const std::string in = pick_name(ort_input_names(s), wanted_text_input_, "text input", spec_.id);
        const std::string out = pick_name(ort_output_names(s), wanted_text_output_, "text output", spec_.id);
        const size_t idx = input_index(s, in);
        const int64_t n = first_dim_fixed_to_one(s, idx) ? 1 : std::min(batch_size_, 16);
        const std::array<int64_t, 2> shape{n, context_length_};
        const size_t count = static_cast<size_t>(n * context_length_);
        const auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
        std::vector<int64_t> ids64(count, 1);
        std::vector<int32_t> ids32(count, 1);
        std::vector<Ort::Value> inputs;
        std::vector<std::string> names{in};
        const bool int32 =
            s.GetInputTypeInfo(idx).GetTensorTypeAndShapeInfo().GetElementType() == ONNX_TENSOR_ELEMENT_DATA_TYPE_INT32;
        auto tensor = [&] {
            return int32 ? Ort::Value::CreateTensor<int32_t>(mem, ids32.data(), count, shape.data(), 2)
                         : Ort::Value::CreateTensor<int64_t>(mem, ids64.data(), count, shape.data(), 2);
        };
        inputs.push_back(tensor());
        if (!wanted_text_mask_.empty()) {
            names.push_back(pick_name(ort_input_names(s), wanted_text_mask_, "attention mask input", spec_.id));
            inputs.push_back(tensor());  // all ones: every position attended
        }
        std::vector<const char*> in_names;
        for (const auto& name : names) in_names.push_back(name.c_str());
        const char* out_names[] = {out.c_str()};
        s.Run(Ort::RunOptions{nullptr}, in_names.data(), inputs.data(), inputs.size(), out_names, 1);
    };
    // Queries are a few short prompts: the CPU encodes them in milliseconds, loads the graph in
    // about a second and is free while the GPU and Neural Engine run the analysis. CoreML would
    // first compile the graph, which takes minutes while they are busy. (A chosen GPU provider
    // such as CUDA is kept.)
    RuntimeOptions runtime = runtime_;
    const auto& providers = runtime.onnx_providers;
    if (providers.empty() || std::any_of(providers.begin(), providers.end(), [](const std::string& p) {
            return p == "auto" || p.starts_with("coreml");
        })) {
        runtime.onnx_providers = {"cpu"};
    }
    try {
        text_session_ = create_ort_session(file, runtime, probe).session;
    } catch (const Error& e) {
        if (file == full) throw;
        // A half-precision copy that does not load must not break searching.
        log_warn("{} does not load ({}); using {}", path_to_utf8(file.filename()), e.what(),
                 path_to_utf8(full.filename()));
        text_session_ = create_ort_session(full, runtime, probe).session;
    }
    text_input_ = pick_name(ort_input_names(*text_session_), wanted_text_input_, "text input", spec_.id);
    text_output_ = pick_name(ort_output_names(*text_session_), wanted_text_output_, "text output", spec_.id);
    if (!wanted_text_mask_.empty()) {
        text_mask_input_ = pick_name(ort_input_names(*text_session_), wanted_text_mask_, "attention mask input", spec_.id);
    }
    const size_t ti = input_index(*text_session_, text_input_);
    text_input_type_ = text_session_->GetInputTypeInfo(ti).GetTensorTypeAndShapeInfo().GetElementType();
    text_fixed_batch_ = first_dim_fixed_to_one(*text_session_, ti);
}

bool OnnxClipModel::release_buffers() {
    std::unique_lock image_lock(image_mutex_);
    std::unique_lock text_lock(text_mutex_);
    const bool had = image_session_ || text_session_;
    image_session_.reset();
    text_session_.reset();
    if (had) log_debug("encoder '{}': sessions released", spec_.id);
    return had;
}

const std::string& OnnxClipModel::image_provider() {
    std::unique_lock lock(image_mutex_);
    ensure_image();
    return image_provider_;
}

Matrix OnnxClipModel::read_output(Ort::Value& value, const std::string& name) {
    const auto info = value.GetTensorTypeAndShapeInfo();
    const auto shape = info.GetShape();
    if (shape.size() != 2) {
        throw Error(ErrorCode::Model, "output '" + name + "' must be 2-D [batch, dim], got rank " + std::to_string(shape.size()));
    }
    Matrix m(static_cast<int>(shape[0]), static_cast<int>(shape[1]));
    if (info.GetElementType() == ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT16) {  // half-precision graphs
        const auto* data = value.GetTensorData<Ort::Float16_t>();
        for (size_t i = 0; i < m.data.size(); ++i) m.data[i] = data[i].ToFloat();
        return m;
    }
    if (info.GetElementType() != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT) {
        throw Error(ErrorCode::Model, "output '" + name + "' must be float32 or float16");
    }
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
    {
        std::unique_lock lock(image_mutex_);
        ensure_image();
    }
    std::shared_lock lock(image_mutex_);
    if (!image_session_) {  // released between the two locks
        lock.unlock();
        return encode_images(images);
    }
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
    {
        std::unique_lock lock(text_mutex_);
        ensure_text();
    }
    std::shared_lock lock(text_mutex_);
    if (!text_session_) {  // released between the two locks
        lock.unlock();
        return encode_texts(texts);
    }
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
