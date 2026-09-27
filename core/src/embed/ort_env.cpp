#include "embed/ort_env.h"

#include <algorithm>
#include <chrono>
#include <unordered_map>

#include "common/error.h"
#include "common/log.h"
#include "common/strings.h"

#if __has_include(<dml_provider_factory.h>)
#include <dml_provider_factory.h>
#define EMAI_HAS_DML 1
#else
#define EMAI_HAS_DML 0
#endif

namespace emai {
namespace {

std::vector<std::string> expand_providers(const std::vector<std::string>& requested) {
    std::vector<std::string> out;
    for (const std::string& raw : requested) {
        const std::string p = to_lower_ascii(raw);
        if (p == "auto") {
#if defined(__APPLE__)
            for (const char* d : {"coreml", "coreml-nn", "cpu"}) out.emplace_back(d);
#elif defined(_WIN32)
            for (const char* d : {"cuda", "dml", "cpu"}) out.emplace_back(d);
#else
            for (const char* d : {"cuda", "cpu"}) out.emplace_back(d);
#endif
        } else {
            out.push_back(p);
            // CoreML's ML Program format rejects some graphs its older format accepts.
            if (p == "coreml") out.emplace_back("coreml-nn");
        }
    }
    if (std::find(out.begin(), out.end(), "cpu") == out.end()) out.emplace_back("cpu");
    // de-duplicate, keep order
    std::vector<std::string> uniq;
    for (auto& p : out) {
        if (std::find(uniq.begin(), uniq.end(), p) == uniq.end()) uniq.push_back(p);
    }
    return uniq;
}

// Provider/model pairs that failed to load, persisted so later starts skip straight
// to a working provider. Keyed by model path, size, modification time and ORT
// version, so a new model file or ORT release is tried again.
class ProviderFailures {
public:
    explicit ProviderFailures(const fs::path& dir) : file_(dir.empty() ? fs::path() : dir / "failures.json") {
        if (file_.empty() || !fs::exists(file_)) return;
        try {
            data_ = parse_json(read_text_file(file_), "failures.json");
        } catch (const Error&) {
            data_ = Json::object();
        }
        if (!data_.is_object()) data_ = Json::object();
    }

    bool failed_before(const fs::path& model, const std::string& provider) const {
        return data_.contains(key(model, provider));
    }

    void remember(const fs::path& model, const std::string& provider, const std::string& error) {
        if (file_.empty()) return;
        data_[key(model, provider)] = error.substr(0, 300);
        try {
            fs::create_directories(file_.parent_path());
            write_file_atomic(file_, data_.dump(1));
        } catch (const std::exception& e) {
            log_debug("cannot record provider failure: {}", e.what());
        }
    }

private:
    static std::string key(const fs::path& model, const std::string& provider) {
        std::error_code ec;
        const auto size = fs::file_size(model, ec);
        // libc++'s file_clock uses an __int128 rep, which std::to_string has no overload for.
        const auto mtime =
            std::chrono::duration_cast<std::chrono::nanoseconds>(fs::last_write_time(model, ec).time_since_epoch())
                .count();
        return provider + "|" + Ort::GetVersionString() + "|" + path_to_utf8(model) + "|" + std::to_string(size) + "|" +
               std::to_string(mtime);
    }

    fs::path file_;
    Json data_ = Json::object();
};

bool provider_compiled(const std::string& ort_name) {
    const auto avail = ort_available_providers();
    return std::find(avail.begin(), avail.end(), ort_name) != avail.end();
}

// Returns false when the provider is not available in this ORT build.
bool append_provider(Ort::SessionOptions& so, const std::string& name, const RuntimeOptions& runtime) {
    if (name == "cpu") return true;
    if (name == "cuda") {
        if (!provider_compiled("CUDAExecutionProvider")) return false;
        OrtCUDAProviderOptionsV2* opts = nullptr;
        Ort::ThrowOnError(Ort::GetApi().CreateCUDAProviderOptions(&opts));
        std::unique_ptr<OrtCUDAProviderOptionsV2, void (*)(OrtCUDAProviderOptionsV2*)> guard(
            opts, Ort::GetApi().ReleaseCUDAProviderOptions);
        so.AppendExecutionProvider_CUDA_V2(*opts);
        return true;
    }
    if (name == "tensorrt") {
        if (!provider_compiled("TensorrtExecutionProvider")) return false;
        OrtTensorRTProviderOptionsV2* opts = nullptr;
        Ort::ThrowOnError(Ort::GetApi().CreateTensorRTProviderOptions(&opts));
        std::unique_ptr<OrtTensorRTProviderOptionsV2, void (*)(OrtTensorRTProviderOptionsV2*)> guard(
            opts, Ort::GetApi().ReleaseTensorRTProviderOptions);
        so.AppendExecutionProvider_TensorRT_V2(*opts);
        return true;
    }
    if (name == "dml" || name == "directml") {
#if EMAI_HAS_DML
        if (!provider_compiled("DmlExecutionProvider")) return false;
        so.DisableMemPattern();
        so.SetExecutionMode(ORT_SEQUENTIAL);
        Ort::ThrowOnError(OrtSessionOptionsAppendExecutionProvider_DML(so, 0));
        return true;
#else
        return false;
#endif
    }
    static const std::unordered_map<std::string, std::pair<std::string, std::string>> generic = {
        {"coreml", {"CoreML", "CoreMLExecutionProvider"}},
        {"coreml-nn", {"CoreML", "CoreMLExecutionProvider"}},
        {"qnn", {"QNN", "QNNExecutionProvider"}},
        {"openvino", {"OpenVINO", "OpenVINOExecutionProvider"}},
        {"xnnpack", {"XNNPACK", "XnnpackExecutionProvider"}},
        {"webgpu", {"WebGPU", "WebGpuExecutionProvider"}},
    };
    const auto it = generic.find(name);
    if (it == generic.end()) {
        log_warn("unknown ONNX Runtime provider '{}'", name);
        return false;
    }
    if (!provider_compiled(it->second.second)) return false;
    std::unordered_map<std::string, std::string> options;
    if (name == "coreml" || name == "coreml-nn") {
        options["ModelFormat"] = name == "coreml" ? "MLProgram" : "NeuralNetwork";
        // Keep compiled CoreML models between runs: compiling a large encoder takes ~10 s.
        if (!runtime.provider_cache_dir.empty()) {
            const fs::path dir = runtime.provider_cache_dir / name;
            std::error_code ec;
            fs::create_directories(dir, ec);
            if (!ec) options["ModelCacheDirectory"] = path_to_utf8(dir);
        }
    }
    so.AppendExecutionProvider(it->second.first, options);
    return true;
}

}  // namespace

Ort::Env& ort_env() {
    static Ort::Env env(ORT_LOGGING_LEVEL_WARNING, "emai");
    return env;
}

std::vector<std::string> ort_available_providers() {
    static const std::vector<std::string> providers = Ort::GetAvailableProviders();
    return providers;
}

OrtSessionHandle create_ort_session(const fs::path& model, const RuntimeOptions& runtime) {
    if (!fs::exists(model)) throw Error(ErrorCode::NotFound, "ONNX model not found: " + path_to_utf8(model));
    std::string last_error;
    ProviderFailures failures(runtime.provider_cache_dir);
    for (const std::string& provider : expand_providers(runtime.onnx_providers)) {
        try {
            Ort::SessionOptions so;
            so.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_ALL);
            if (runtime.onnx_threads > 0) so.SetIntraOpNumThreads(runtime.onnx_threads);
            // The CPU arena only ever grows to the largest batch seen; without it,
            // buffers go back to the heap after each run (and to the OS on trim).
            if (!runtime.memory.onnx_cpu_arena) so.DisableCpuMemArena();
            if (provider.starts_with("coreml") && failures.failed_before(model, provider)) {
                log_info("skipping provider '{}' for {}: it failed on this model before", provider,
                         path_to_utf8(model.filename()));
                continue;
            }
            if (!append_provider(so, provider, runtime)) continue;
            auto session = std::make_unique<Ort::Session>(ort_env(), model.c_str(), so);
            log_info("loaded {} with ONNX Runtime provider '{}'", path_to_utf8(model.filename()), provider);
            return {std::move(session), provider};
        } catch (const Ort::Exception& e) {
            last_error = e.what();
            log_warn("provider '{}' failed for {}: {}", provider, path_to_utf8(model.filename()), e.what());
            // CoreML compile failures are deterministic for a given model file; others
            // (e.g. CUDA out of memory) can be transient and are retried next time.
            if (provider.starts_with("coreml")) failures.remember(model, provider, e.what());
        }
    }
    throw Error(ErrorCode::Model, "cannot load ONNX model " + path_to_utf8(model) + ": " + last_error);
}

std::vector<std::string> ort_input_names(Ort::Session& session) {
    Ort::AllocatorWithDefaultOptions alloc;
    std::vector<std::string> names;
    for (size_t i = 0; i < session.GetInputCount(); ++i) names.emplace_back(session.GetInputNameAllocated(i, alloc).get());
    return names;
}

std::vector<std::string> ort_output_names(Ort::Session& session) {
    Ort::AllocatorWithDefaultOptions alloc;
    std::vector<std::string> names;
    for (size_t i = 0; i < session.GetOutputCount(); ++i) names.emplace_back(session.GetOutputNameAllocated(i, alloc).get());
    return names;
}

}  // namespace emai
