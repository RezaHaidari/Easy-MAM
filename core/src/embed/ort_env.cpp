#include "embed/ort_env.h"

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

#include <algorithm>
#include <cstdlib>
#include <optional>
#include <set>
#include <chrono>
#include <unordered_map>

#include "common/error.h"
#include "common/log.h"
#include "common/memory.h"
#include "common/strings.h"
#include "embed/onnx_external.h"
#include "index/data_cache.h"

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
#if defined(__APPLE__) && (TARGET_OS_SIMULATOR || defined(EMAI_IOS))
            // iOS: compiling a model for CoreML (and timing it against the CPU) needs several
            // times the model's size in memory, which is more than a phone lets an app use;
            // the simulator's CoreML also lacks the GPU and Neural Engine. The CPU runs the
            // same models with memory-mapped weights (and the same results).
            out.emplace_back("cpu");
#elif defined(__APPLE__)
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

    // The provider measured fastest for this model file, if any.
    std::optional<std::string> chosen(const fs::path& model) const {
        const auto it = data_.find(key(model, "fastest"));
        if (it == data_.end() || !it->is_string()) return std::nullopt;
        return it->get<std::string>();
    }

    void choose(const fs::path& model, const std::string& provider) { store(key(model, "fastest"), provider); }

    void remember(const fs::path& model, const std::string& provider, const std::string& error) {
        store(key(model, provider), error.substr(0, 300));
    }

private:
    void store(const std::string& k, const std::string& value) {
        if (file_.empty()) return;
        data_[k] = value;
        try {
            fs::create_directories(file_.parent_path());
            write_file_atomic(file_, data_.dump(1));
        } catch (const std::exception& e) {
            log_debug("cannot record provider failure: {}", e.what());
        }
    }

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

// Which compiled-model folder (CoreML's ModelCacheDirectory/<hash>) belongs to which model
// file, so stale copies can be deleted: they are large (a copy of the weights each) and are
// otherwise never cleaned up.
class CompiledCache {
public:
    static constexpr int64_t kMaxUnknownBytes = int64_t{4} << 30;
    // Untracked folders (compiled before tracking, or by a model now served by another
    // provider) older than this go; one still in use is simply compiled again, then tracked.
    static constexpr auto kMaxUnknownAge = std::chrono::hours(24 * 7);

    explicit CompiledCache(fs::path dir) : dir_(std::move(dir)), index_file_(dir_ / "index.json") {
        std::error_code ec;
        if (fs::exists(index_file_, ec)) {
            try {
                index_ = parse_json(read_text_file(index_file_), "index.json");
            } catch (const Error&) {
                index_ = Json::object();
            }
        }
        if (!index_.is_object()) index_ = Json::object();
    }

    std::set<std::string> folders() const {
        std::set<std::string> out;
        std::error_code ec;
        if (!fs::is_directory(dir_, ec)) return out;
        for (const auto& e : fs::directory_iterator(dir_, ec)) {
            if (e.is_directory(ec)) out.insert(path_to_utf8(e.path().filename()));
        }
        return out;
    }

    // Before loading `model`: drop its folders compiled from another version of the file,
    // folders of deleted models, and unknown folders beyond the size cap.
    void prune(const fs::path& model) {
        const std::string path = path_to_utf8(model);
        const std::string signature = file_signature(model);
        std::error_code ec;
        for (auto it = index_.begin(); it != index_.end();) {
            const std::string owner = get_or<std::string>(it.value(), "model", "");
            const bool stale = owner == path ? get_or<std::string>(it.value(), "signature", "") != signature
                                             : !fs::exists(path_from_utf8(owner), ec);
            if (stale) {
                log_info("removing compiled model cache of {}", path_to_utf8(path_from_utf8(owner).filename()));
                fs::remove_all(dir_ / it.key(), ec);
                it = index_.erase(it);
            } else {
                ++it;
            }
        }
        std::vector<std::pair<fs::file_time_type, fs::path>> unknown;
        int64_t unknown_bytes = 0;
        for (const std::string& f : folders()) {
            if (index_.contains(f)) continue;
            const fs::path folder = dir_ / f;
            int64_t bytes = 0;
            for (const auto& e : fs::recursive_directory_iterator(folder, ec)) {
                if (e.is_regular_file(ec)) bytes += static_cast<int64_t>(e.file_size(ec));
            }
            unknown_bytes += bytes;
            unknown.emplace_back(fs::last_write_time(folder, ec), folder);
        }
        std::sort(unknown.begin(), unknown.end());
        const auto too_old = fs::file_time_type::clock::now() - kMaxUnknownAge;
        for (const auto& [written, folder] : unknown) {
            if (unknown_bytes <= kMaxUnknownBytes && written >= too_old) break;
            int64_t bytes = 0;
            for (const auto& e : fs::recursive_directory_iterator(folder, ec)) {
                if (e.is_regular_file(ec)) bytes += static_cast<int64_t>(e.file_size(ec));
            }
            log_info("removing an old compiled model cache ({} MB)", bytes >> 20);
            fs::remove_all(folder, ec);
            unknown_bytes -= bytes;
        }
        save();
    }

    // After loading `model`: folders that appeared belong to it.
    void claim(const fs::path& model, const std::set<std::string>& before) {
        bool changed = false;
        for (const std::string& f : folders()) {
            if (before.contains(f) || index_.contains(f)) continue;
            index_[f] = Json{{"model", path_to_utf8(model)}, {"signature", file_signature(model)}};
            changed = true;
        }
        if (changed) save();
    }

private:
    void save() {
        try {
            fs::create_directories(dir_);
            write_file_atomic(index_file_, index_.dump(1));
        } catch (const std::exception& e) {
            log_debug("cannot write compiled model index: {}", e.what());
        }
    }

    fs::path dir_;
    fs::path index_file_;
    Json index_ = Json::object();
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
    static Ort::Env env = [] {
        // Everything stays on this machine: the mobile ONNX Runtime packages would otherwise
        // send usage telemetry to Microsoft (the variable is read when the environment is made).
#if defined(_WIN32)
        _putenv_s("ORT_DISABLE_TELEMETRY", "1");
#else
        setenv("ORT_DISABLE_TELEMETRY", "1", 1);
#endif
        Ort::Env e(ORT_LOGGING_LEVEL_WARNING, "emai");
        e.DisableTelemetryEvents();
        return e;
    }();
    return env;
}

std::vector<std::string> ort_available_providers() {
    static const std::vector<std::string> providers = Ort::GetAvailableProviders();
    return providers;
}

OrtSessionHandle create_ort_session(const fs::path& model, const RuntimeOptions& runtime, const OrtProbe& probe) {
    if (!fs::exists(model)) throw Error(ErrorCode::NotFound, "ONNX model not found: " + path_to_utf8(model));
    // Devices with a per-app memory limit (iOS): weights inside a large model file would be
    // copied into the process when the session loads (a 1 GB text encoder briefly needs
    // 2.5 GB and gets the app killed). Moved to a sibling file once, they are memory-mapped
    // instead: same results, a fraction of the footprint.
    if (app_memory_limited()) {
        std::error_code ec;
        if (fs::file_size(model, ec) >= (64u << 20) && !ec) {
            std::string why;
            if (!externalize_onnx_weights(model, 1024, &why)) {
                log_debug("{} keeps its weights inline: {}", path_to_utf8(model.filename()), why);
            }
        }
    }
    std::string last_error;
    ProviderFailures failures(runtime.provider_cache_dir);
    const std::string name = path_to_utf8(model.filename());

    auto try_create = [&](const std::string& provider) -> std::optional<OrtSessionHandle> {
        try {
            Ort::SessionOptions so;
            so.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_ALL);
            // ORT's default spreads work over every core; on Apple Silicon the efficiency
            // cores then hold the performance ones back.
            so.SetIntraOpNumThreads(runtime.onnx_threads > 0 ? runtime.onnx_threads : compute_threads());
            // The CPU arena only ever grows to the largest batch seen; without it,
            // buffers go back to the heap after each run (and to the OS on trim).
            if (!runtime.memory.onnx_cpu_arena) so.DisableCpuMemArena();
            if (provider.starts_with("coreml") && failures.failed_before(model, provider)) {
                log_info("skipping provider '{}' for {}: it failed on this model before", provider, name);
                return std::nullopt;
            }
            std::optional<CompiledCache> compiled;
            std::set<std::string> before;
            if (provider.starts_with("coreml") && !runtime.provider_cache_dir.empty()) {
                compiled.emplace(runtime.provider_cache_dir / provider);
                compiled->prune(model);
                before = compiled->folders();
            }
            if (!append_provider(so, provider, runtime)) return std::nullopt;
            auto session = std::make_unique<Ort::Session>(ort_env(), model.c_str(), so);
            if (compiled) compiled->claim(model, before);
            return OrtSessionHandle{std::move(session), provider};
        } catch (const Ort::Exception& e) {
            last_error = e.what();
            log_warn("provider '{}' failed for {}: {}", provider, name, e.what());
            // CoreML compile failures are deterministic for a given model file; others
            // (e.g. CUDA out of memory) can be transient and are retried next time.
            if (provider.starts_with("coreml")) failures.remember(model, provider, e.what());
            return std::nullopt;
        }
    };

    // Keep the compiled-model caches tidy whichever provider wins.
    if (!runtime.provider_cache_dir.empty()) {
        for (const char* p : {"coreml", "coreml-nn"}) {
            std::error_code ec;
            if (fs::is_directory(runtime.provider_cache_dir / p, ec)) CompiledCache(runtime.provider_cache_dir / p).prune(model);
        }
    }
    std::vector<std::string> order = expand_providers(runtime.onnx_providers);
    const bool automatic =
        probe && order.size() > 1 &&
        std::find(runtime.onnx_providers.begin(), runtime.onnx_providers.end(), "auto") != runtime.onnx_providers.end();
    if (automatic) {
        if (const auto fastest = failures.chosen(model)) {
            // Measured before: try that provider first (the others remain as fallbacks).
            const auto it = std::find(order.begin(), order.end(), *fastest);
            if (it != order.end()) std::rotate(order.begin(), it, it + 1);
        } else {
            // First load of this file: time each provider on a representative input.
            std::optional<OrtSessionHandle> best;
            double best_ms = 0;
            for (const std::string& provider : order) {
                auto handle = try_create(provider);
                if (!handle) continue;
                try {
                    probe(*handle->session);  // warm-up (first runs build kernels and caches)
                    const auto t0 = std::chrono::steady_clock::now();
                    probe(*handle->session);
                    probe(*handle->session);
                    const double ms =
                        std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count() / 2;
                    log_info("{}: {:.0f} ms per batch with '{}'", name, ms, provider);
                    if (!best || ms < best_ms) {
                        best = std::move(handle);  // the slower session is freed here
                        best_ms = ms;
                    }
                } catch (const Ort::Exception& e) {
                    log_warn("provider '{}' cannot run {}: {}", provider, name, e.what());
                    if (provider.starts_with("coreml")) failures.remember(model, provider, e.what());
                }
            }
            if (best) {
                failures.choose(model, best->provider);
                log_info("loaded {} with ONNX Runtime provider '{}' (fastest here)", name, best->provider);
                return std::move(*best);
            }
        }
    }
    for (const std::string& provider : order) {
        if (auto handle = try_create(provider)) {
            log_info("loaded {} with ONNX Runtime provider '{}'", name, provider);
            return std::move(*handle);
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
