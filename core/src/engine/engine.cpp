#include "engine/engine.h"

#include <cmath>
#include <cstring>
#include <format>
#include <span>

#include "common/log.h"
#include "common/memory.h"
#include "decode/proxy.h"
#include "emai/build_info.h"
#include "embed/onnx_clip_model.h"
#include "embed/ort_env.h"
#include "index/data_cache.h"
#include "index/fingerprint.h"
#include "index/video_index.h"
#include "pipeline/analyze_job.h"
#include "pipeline/assist_job.h"
#include "pipeline/image_job.h"
#include "pipeline/index_job.h"
#include "pipeline/query_job.h"
#include "pipeline/search_job.h"

#if EMAI_WITH_LLAMA
#include <ggml-backend.h>
#endif

namespace emai {

// A single worker thread with a FIFO queue. Indexing and querying use separate
// lanes so a long indexing job never blocks searches on other videos.
class Engine::Lane {
public:
    Lane() : thread_([this] { loop(); }) {}
    ~Lane() {
        {
            std::lock_guard lock(mutex_);
            stop_ = true;
        }
        cv_.notify_all();
        thread_.join();
    }
    void post(std::function<void()> task) {
        {
            std::lock_guard lock(mutex_);
            tasks_.push_back(std::move(task));
        }
        cv_.notify_one();
    }

private:
    void loop() {
        while (true) {
            std::function<void()> task;
            {
                std::unique_lock lock(mutex_);
                cv_.wait(lock, [&] { return stop_ || !tasks_.empty(); });
                if (tasks_.empty()) return;  // stop requested and queue drained
                task = std::move(tasks_.front());
                tasks_.pop_front();
            }
            task();
        }
    }
    std::mutex mutex_;
    std::condition_variable cv_;
    std::deque<std::function<void()>> tasks_;
    bool stop_ = false;
    std::thread thread_;
};

Engine::Engine(const EngineConfig& config, BackendRegistry registry)
    : registry_(std::move(registry)),
      config_(std::make_shared<const EngineConfig>(config)),
      data_cache_(config.runtime.memory.index_cache_mb << 20),
      search_index_(config.runtime.memory.index_cache_mb << 20),
      index_lane_(std::make_unique<Lane>()),
      query_lane_(std::make_unique<Lane>()),
      assist_lane_(std::make_unique<Lane>()) {
    encoder_.role = "frame_encoder";
    verifier_.role = "verifier";
    generator_.role = "generator";
    transcriber_.role = "transcriber";
    segmenter_.role = "segmenter";
    Log::set_level(config.log_level);
    std::error_code ec;
    fs::create_directories(config.cache_dir, ec);
    text_cache_.set_directory(config.cache_dir / "text");
    search_index_.set_root(config.cache_dir);
    janitor_ = std::thread([this] { janitor_loop(); });
}

Engine::~Engine() {
    {
        std::lock_guard lock(janitor_mutex_);
        janitor_stop_ = true;
    }
    janitor_cv_.notify_all();
    janitor_.join();
    {
        std::lock_guard lock(jobs_mutex_);
        for (auto& [_, job] : jobs_) job.cancel->cancel();
    }
    index_lane_.reset();  // joins after running jobs observe cancellation
    query_lane_.reset();
    assist_lane_.reset();
}

void Engine::reconfigure(const EngineConfig& config) {
    Log::set_level(config.log_level);
    std::error_code ec;
    fs::create_directories(config.cache_dir, ec);
    data_cache_.set_index_budget(config.runtime.memory.index_cache_mb << 20);
    text_cache_.set_directory(config.cache_dir / "text");
    search_index_.set_budget(config.runtime.memory.index_cache_mb << 20);
    search_index_.set_root(config.cache_dir);
    std::lock_guard lock(config_mutex_);
    config_ = std::make_shared<const EngineConfig>(config);
}

// ---- model residency ------------------------------------------------------------------------

namespace {

using Clock = std::chrono::steady_clock;

// Resident size estimate: the model's files (weights dominate).
int64_t model_bytes(const ModelSpec& spec) {
    int64_t total = 0;
    std::error_code ec;
    if (spec.dir.empty() || !fs::is_directory(spec.dir, ec)) return 0;
    for (const auto& e : fs::directory_iterator(spec.dir, ec)) {
        if (e.is_regular_file(ec)) total += static_cast<int64_t>(e.file_size(ec));
    }
    return total;
}

template <class T>
bool release_model_buffers(T& model) {
    if constexpr (requires { model.release_buffers(); }) {
        return model.release_buffers();
    } else {
        return false;
    }
}

}  // namespace

template <class F>
void Engine::for_each_slot(F&& f) {
    f(encoder_);
    f(verifier_);
    f(generator_);
    f(transcriber_);
    f(segmenter_);
}

template <class F>
void Engine::for_each_slot(F&& f) const {
    f(encoder_);
    f(verifier_);
    f(generator_);
    f(transcriber_);
    f(segmenter_);
}

namespace {

// Memory the GPU may use for models (Metal: the recommended working set, which on
// Apple Silicon is part of the unified RAM; CUDA: VRAM). 0 when there is no GPU.
int64_t gpu_memory_bytes() {
#if defined(EMAI_IOS)
    // Unified memory inside the app's own limit (already the budget). Asking ggml would also
    // compile its whole Metal library at startup, delaying the app's first screen.
    return 0;
#elif EMAI_WITH_LLAMA
    static const int64_t total = [] {
        ggml_backend_dev_t dev = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU);
        if (!dev) return int64_t{0};
        size_t free = 0, all = 0;
        ggml_backend_dev_memory(dev, &free, &all);
        return static_cast<int64_t>(all);
    }();
    return total;
#else
    return 0;
#endif
}

}  // namespace

int64_t Engine::budget_bytes(const EngineConfig& config) const {
    const int64_t mb = config.runtime.memory.budget_mb;
    if (mb < 0) return INT64_MAX;
    if (mb > 0) return mb << 20;
    const int64_t physical = physical_memory_bytes();
    // iOS: `physical` is already this app's own limit, of which the models may take most.
    int64_t budget = physical <= 0 ? INT64_MAX : app_memory_limited() ? physical / 100 * 80 : physical / 10 * 6;
    // Models run on the GPU when there is one: stay within what it can hold, with room
    // for the vision-language model's context and compute buffers.
    if (const int64_t gpu = gpu_memory_bytes(); gpu > 0) budget = std::min(budget, gpu / 100 * 85);
    return budget;
}

template <class T>
std::shared_ptr<T> Engine::lease(ModelSlot<T>& slot) {
    // caller holds models_mutex_
    slot.last_used = Clock::now();
    slot.light = false;
    std::shared_ptr<T> real = slot.model;
    T* raw = real.get();
    return std::shared_ptr<T>(raw, [this, &slot, real = std::move(real)](T*) mutable {
        std::lock_guard lock(models_mutex_);
        if (slot.model.get() == real.get()) slot.last_used = Clock::now();
        real.reset();  // may destroy an already-unloaded model
    });
}

void Engine::make_room(int64_t needed, const void* exclude, const EngineConfig& config,
                       std::vector<std::shared_ptr<void>>& doomed) {
    const int64_t budget = budget_bytes(config);
    auto loaded = [&] {
        int64_t total = 0;
        for_each_slot([&](auto& slot) {
            if (slot.model && &slot != exclude) total += slot.bytes;
        });
        return total;
    };
    while (loaded() + needed > budget) {
        int64_t best = -1;
        std::function<void()> unload;
        for_each_slot([&](auto& slot) {
            if (&slot == exclude || !slot.model || slot.model.use_count() > 1 || slot.bytes <= best) return;
            best = slot.bytes;
            unload = [&slot, &doomed] {
                log_info("unloading idle {} '{}' to stay within the memory budget", slot.role, slot.id);
                doomed.push_back(std::move(slot.model));
                slot.key.clear();
            };
        });
        if (!unload) {
            log_warn("loading a model beyond the memory budget ({} MB): the other models are in use", budget >> 20);
            return;
        }
        unload();
    }
}

template <class T>
std::shared_ptr<T> Engine::acquire(ModelSlot<T>& slot, const std::string& key, const ModelSpec& spec,
                                   const EngineConfig& config, const std::function<std::shared_ptr<T>()>& create) {
    {
        std::lock_guard lock(models_mutex_);
        if (slot.model && slot.key == key) return lease(slot);
    }
    std::lock_guard load(slot.load_mutex);  // one loader per role; others wait for its result
    std::vector<std::shared_ptr<void>> doomed;
    {
        std::lock_guard lock(models_mutex_);
        if (slot.model && slot.key == key) return lease(slot);
        if (slot.model) doomed.push_back(std::move(slot.model));  // replaced by another model
        slot.key.clear();
        // Small models (a mask model, a light encoder) cost little and are often used between
        // large ones: they neither evict others nor get evicted by this rule.
        const int64_t kSmallModel = config.runtime.memory.small_model_mb << 20;
        if (config.runtime.memory.exclusive() && model_bytes(spec) >= kSmallModel) {
            // Unified memory shared with the GPU: two large models at once push the system into
            // swap or out of GPU memory, so idle ones make way first (models in use stay).
            for_each_slot([&](auto& other) {
                if (static_cast<const void*>(&other) == static_cast<const void*>(&slot) || !other.model ||
                    other.model.use_count() > 1 || other.bytes < kSmallModel) {
                    return;
                }
                log_info("unloading idle {} '{}' before loading the {}", other.role, other.id, slot.role);
                doomed.push_back(std::move(other.model));
                other.key.clear();
                other.light = false;
            });
        }
        make_room(model_bytes(spec), &slot, config, doomed);
    }
    const bool freed = !doomed.empty();
    doomed.clear();  // outside the lock; running jobs keep their lease alive
    if (freed) release_free_heap();

    std::shared_ptr<T> model = create();  // slow (seconds for a VLM): no engine lock held
    std::lock_guard lock(models_mutex_);
    slot.model = std::move(model);
    slot.key = key;
    slot.id = spec.id;
    slot.bytes = model_bytes(spec);
    return lease(slot);
}

std::vector<std::string> Engine::sweep(int level) {
    const auto config = snapshot();
    const MemoryOptions& mo = config->runtime.memory;
    const auto now = Clock::now();
    std::vector<std::shared_ptr<void>> doomed;
    std::vector<std::function<bool()>> lighten;
    std::vector<std::string> released;
    {
        std::lock_guard lock(models_mutex_);
        for_each_slot([&](auto& slot) {
            if (!slot.model || slot.model.use_count() > 1) return;  // absent or in use
            const auto idle = std::chrono::duration_cast<std::chrono::seconds>(now - slot.last_used).count();
            if (level >= 2 || (level < 0 && mo.keep_warm_sec > 0 && idle >= mo.keep_warm_sec)) {
                log_info("unloading idle {} '{}'", slot.role, slot.id);
                released.push_back(slot.id);
                doomed.push_back(std::move(slot.model));
                slot.key.clear();
                slot.light = false;
            } else if (!slot.light && (level >= 1 || idle >= mo.context_idle_sec)) {
                slot.light = true;
                auto model = slot.model;
                const std::string id = slot.id;
                lighten.push_back([model, id, &released] {
                    if (!release_model_buffers(*model)) return false;
                    released.push_back(id + " (buffers)");
                    return true;
                });
            }
        });
    }
    bool freed = !doomed.empty();
    doomed.clear();
    for (auto& f : lighten) freed = f() || freed;  // may wait for a request in progress
    if (freed) release_free_heap();
    return released;
}

void Engine::janitor_loop() {
    std::unique_lock lock(janitor_mutex_);
    while (!janitor_cv_.wait_for(lock, std::chrono::seconds(5), [&] { return janitor_stop_; })) {
        lock.unlock();
        try {
            sweep(-1);
        } catch (const std::exception& e) {
            log_warn("memory sweep failed: {}", e.what());
        }
        lock.lock();
    }
}

Json Engine::trim(int level) {
    const int64_t before = process_resident_bytes();
    std::vector<std::string> released;
    if (level >= 1) {
        released = sweep(level);
        data_cache_.clear();
        text_cache_.clear();
    }
    release_free_heap();
    return Json{{"rss_before", before}, {"rss_after", process_resident_bytes()}, {"released", released}};
}

Json Engine::memory_info() const {
    const auto config = snapshot();
    const auto now = Clock::now();
    Json models = Json::array();
    {
        std::lock_guard lock(models_mutex_);
        for_each_slot([&](const auto& slot) {
            if (!slot.model) return;
            const bool active = slot.model.use_count() > 1;
            models.push_back({{"role", slot.role},
                              {"id", slot.id},
                              {"bytes", slot.bytes},
                              {"state", active ? "active" : slot.light ? "light" : "ready"},
                              {"idle_sec", active ? 0 : std::chrono::duration_cast<std::chrono::seconds>(now - slot.last_used).count()}});
        });
    }
    const DataCache::Stats cache = data_cache_.stats();
    const int64_t budget = budget_bytes(*config);
    return Json{{"rss_bytes", process_resident_bytes()},
                {"peak_rss_bytes", process_peak_resident_bytes()},
                {"gpu_bytes", gpu_memory_bytes()},
                {"physical_bytes", physical_memory_bytes()},
                {"device_bytes", device_memory_bytes()},
                {"available_bytes", available_memory_bytes() < 0 ? Json() : Json(available_memory_bytes())},
                {"paused", paused()},
                {"budget_bytes", budget == INT64_MAX ? Json() : Json(budget)},
                {"models", models},
                {"cache", {{"index_bytes", cache.index_bytes}, {"indexes", cache.indexes}, {"analyses", cache.analyses}}}};
}

std::shared_ptr<const EngineConfig> Engine::snapshot() const {
    std::lock_guard lock(config_mutex_);
    return config_;
}

std::shared_ptr<IEmbeddingModel> Engine::encoder_for(const EngineConfig& config) {
    if (config.frame_encoder.is_null()) {
        throw Error(ErrorCode::InvalidArgument, "no frame encoder model is configured (models.frame_encoder)");
    }
    const ModelSpec spec = load_model_spec(config.frame_encoder, roles::kFrameEncoder);
    const std::string key = spec.id + "|" + path_to_utf8(spec.dir) + "|" + spec.params.dump() + "|" +
                            Json(config.runtime.onnx_providers).dump() + "|" +
                            std::to_string(config.runtime.memory.onnx_cpu_arena);
    return acquire<IEmbeddingModel>(encoder_, key, spec, config,
                                    [&] { return registry_.create_embedding_model(spec, config.runtime); });
}

std::shared_ptr<IVerifier> Engine::verifier_for(const EngineConfig& config) {
    if (config.verifier.is_null()) return nullptr;
    const ModelSpec spec = load_model_spec(config.verifier, roles::kVerifier);
    const std::string key = spec.id + "|" + path_to_utf8(spec.dir) + "|" + spec.params.dump() + "|" +
                            std::to_string(config.runtime.llama_gpu_layers.value_or(-999));
    auto verifier = acquire<IVerifier>(verifier_, key, spec, config,
                                       [&] { return registry_.create_verifier(spec, config.runtime); });
    return verifier.get() ? verifier : nullptr;  // the "none" backend
}

std::shared_ptr<IVerifier> Engine::generator_for(const EngineConfig& config, const Json& model) {
    if (model.is_null()) return verifier_for(config);
    const ModelSpec spec = load_model_spec(model, roles::kVerifier);
    const std::string key = spec.id + "|" + path_to_utf8(spec.dir) + "|" + spec.params.dump() + "|" +
                            std::to_string(config.runtime.llama_gpu_layers.value_or(-999));
    {
        // The verifier itself: share its loaded model instead of loading it twice.
        std::lock_guard lock(models_mutex_);
        if (verifier_.model && verifier_.key == key) return lease(verifier_);
    }
    auto generator = acquire<IVerifier>(generator_, key, spec, config,
                                        [&] { return registry_.create_verifier(spec, config.runtime); });
    return generator.get() ? generator : nullptr;
}

std::shared_ptr<ISegmenter> Engine::segmenter_for(const EngineConfig& config) {
    if (config.segmenter.is_null()) return nullptr;
    const ModelSpec spec = load_model_spec(config.segmenter, roles::kSegmenter);
    const std::string key = spec.id + "|" + path_to_utf8(spec.dir) + "|" + spec.params.dump() + "|" +
                            Json(config.runtime.onnx_providers).dump();
    auto segmenter = acquire<ISegmenter>(segmenter_, key, spec, config,
                                         [&] { return registry_.create_segmenter(spec, config.runtime); });
    return segmenter.get() ? segmenter : nullptr;
}

std::shared_ptr<ITranscriber> Engine::transcriber_for(const EngineConfig& config) {
    if (config.transcriber.is_null()) return nullptr;
    const ModelSpec spec = load_model_spec(config.transcriber, roles::kTranscriber);
    const std::string key = spec.id + "|" + path_to_utf8(spec.dir) + "|" + spec.params.dump();
    auto transcriber = acquire<ITranscriber>(transcriber_, key, spec, config,
                                             [&] { return registry_.create_transcriber(spec, config.runtime); });
    return transcriber.get() ? transcriber : nullptr;
}

JobContext Engine::make_context(const std::shared_ptr<const EngineConfig>& config, const Json& request) {
    JobContext ctx;
    ctx.registry = &registry_;
    ctx.config = config;
    ctx.pipeline = config->pipeline_with(get_or<Json>(request, "pipeline", Json::object()));
    // Index and query jobs require an encoder (they check); analysis and search work without one.
    if (!config->frame_encoder.is_null()) {
        // Loaded on first use only: a cached index or cached text embeddings need no model at all.
        const ModelSpec spec = load_model_spec(config->frame_encoder, roles::kFrameEncoder);
        ctx.encoder_key = spec.id;
        ctx.encoder_info = embedding_info_from_params(spec.id, spec.params);
        const fs::path text_model = OnnxClipModel::text_model_file(spec, config->runtime);
        ctx.text_key = spec.id + "|" + file_signature(text_model) + "|" + path_to_utf8(text_model.filename());
        ctx.encoder = [this, config] { return encoder_for(*config); };
    }
    ctx.shot_spec = load_model_spec(config->shot_detector, roles::kShotDetector);
    ctx.shot_key = ctx.shot_spec.id + "-" + short_hash(ctx.shot_spec.params.dump());
    ctx.verifier = [this, config] { return verifier_for(*config); };
    ctx.generator = [this, config](const Json& model) { return generator_for(*config, model); };
    ctx.transcriber = [this, config] { return transcriber_for(*config); };
    ctx.segmenter = [this, config] { return segmenter_for(*config); };
    ctx.text_cache = &text_cache_;
    ctx.data = &data_cache_;
    ctx.search = &search_index_;
    return ctx;
}

JobId Engine::enqueue(Lane& lane, const Json& request, EventSink sink,
                      std::function<Json(const Json&, const JobContext&, const EventSink&, const CancelToken&)> run) {
    const JobId id = next_id_++;
    auto token = std::make_shared<CancelToken>(pause_);
    {
        std::lock_guard lock(jobs_mutex_);
        jobs_[id] = {token};
    }
    lane.post([this, id, token, request, sink = std::move(sink), run = std::move(run)] {
        // Log lines written on this thread while the job runs also go to its event stream,
        // up to (not after) the terminal event.
        bool streaming_logs = true;
        const ScopedLogTap tap([&](LogLevel level, std::string_view message) {
            if (streaming_logs) sink(events::log(level, message));
        });
        auto finish = [&](const Json& event) {
            bool idle = false;
            {
                std::lock_guard lock(jobs_mutex_);
                jobs_.erase(id);
                idle = jobs_.empty();
            }
            // Large jobs leave freed heap behind; hand it back to the OS when nothing else runs.
            if (idle) release_free_heap();
            streaming_logs = false;
            sink(event);
        };
        try {
            token->throw_if_cancelled();
            Json result;
            {
                // Scoped so model leases are returned before the job reports completion.
                const JobContext ctx = make_context(snapshot(), request);
                result = run(request, ctx, sink, *token);
            }
            finish(events::done(result));
        } catch (const Cancelled&) {
            finish(events::cancelled());
        } catch (const Error& e) {
            if (token->is_cancelled()) {
                finish(events::cancelled());
            } else {
                log_error("job {} failed: {}", id, e.what());
                finish(events::error(e.code(), e.what()));
            }
        } catch (const std::exception& e) {
            log_error("job {} crashed: {}", id, e.what());
            finish(events::error(ErrorCode::Internal, e.what()));
        }
    });
    return id;
}

JobId Engine::start_index(const Json& request, EventSink sink) {
    return enqueue(*index_lane_, request, std::move(sink), run_index_job);
}

JobId Engine::start_query(const Json& request, EventSink sink) {
    return enqueue(*query_lane_, request, std::move(sink), run_query_job);
}

JobId Engine::start_analyze(const Json& request, EventSink sink) {
    return enqueue(*index_lane_, request, std::move(sink), run_analyze_job);
}

JobId Engine::start_image(const Json& request, EventSink sink) {
    return enqueue(*index_lane_, request, std::move(sink), run_image_job);
}

JobId Engine::start_search(const Json& request, EventSink sink) {
    return enqueue(*query_lane_, request, std::move(sink), run_search_job);
}

JobId Engine::start_generate(const Json& request, EventSink sink) {
    return enqueue(*assist_lane_, request, std::move(sink), run_generate_job);
}

JobId Engine::start_transcribe(const Json& request, std::vector<float> pcm, EventSink sink) {
    auto samples = std::make_shared<const std::vector<float>>(std::move(pcm));
    return enqueue(*assist_lane_, request, std::move(sink),
                   [samples](const Json& r, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel) {
                       return run_transcribe_job(r, *samples, ctx, emit, cancel);
                   });
}

Json Engine::assist_info() const {
    const auto config = snapshot();
    Json out{{"generate", nullptr}, {"transcribe", nullptr}};
    auto spec_of = [](const Json& ref, std::string_view role) -> std::optional<ModelSpec> {
        if (ref.is_null()) return std::nullopt;
        try {
            return load_model_spec(ref, role);
        } catch (const Error& e) {
            log_debug("assistant: {} model unusable: {}", role, e.what());
            return std::nullopt;
        }
    };
    if (auto spec = spec_of(config->verifier, roles::kVerifier); spec && spec->backend == "llama_mtmd") {
        // llama_mtmd models always come with their vision projector.
        out["generate"] = {{"model", spec->id}, {"vision", true}};
    }
    if (auto spec = spec_of(config->transcriber, roles::kTranscriber); spec && spec->backend != "none") {
        out["transcribe"] = {{"model", spec->id}};
    }
    return out;
}

Json Engine::get_analysis(const Json& request) {
    const std::string video = get_or<std::string>(request, "video", "");
    if (video.empty()) throw Error(ErrorCode::InvalidArgument, "analysis request needs 'video'");
    return load_analysis(snapshot()->cache_dir, media_key(request, path_from_utf8(video)));
}

std::string Engine::media_key_of(const Json& request) {
    const std::string video = get_or<std::string>(request, "video", "");
    if (video.empty()) throw Error(ErrorCode::InvalidArgument, "media key request needs 'video'");
    return video_fingerprint(path_from_utf8(video));
}

bool Engine::forget(const Json& request) {
    const std::string key = get_or<std::string>(request, "key", "");
    if (!valid_media_key(key)) throw Error(ErrorCode::InvalidArgument, "forget request needs a valid 'key'");
    const fs::path dir = snapshot()->cache_dir / path_from_utf8(key);
    std::error_code ec;
    if (!fs::is_directory(dir, ec)) return false;
    search_index_.forget(key);
    fs::remove_all(dir, ec);
    if (ec) throw Error(ErrorCode::Io, "cannot remove cached data of " + key + ": " + ec.message());
    log_info("forgot cached data of {}", key);
    return true;
}

JobId Engine::start_failed(const Error& error, EventSink sink) {
    const JobId id = next_id_++;
    query_lane_->post([sink = std::move(sink), code = error.code(), message = std::string(error.what())] {
        sink(events::error(code, message));
    });
    return id;
}

bool Engine::cancel(JobId id) {
    std::lock_guard lock(jobs_mutex_);
    const auto it = jobs_.find(id);
    if (it == jobs_.end()) return false;
    it->second.cancel->cancel();
    return true;
}

VideoInfo Engine::probe(const fs::path& video) {
    auto source = registry_.create_frame_source(snapshot()->pipeline.indexing);
    return source->open(video);
}

Json Engine::extract_thumbnail(const Json& request) {
    const fs::path video = path_from_utf8(get_or<std::string>(request, "video", ""));
    const std::string output = get_or<std::string>(request, "output", "");
    if (output.empty()) throw Error(ErrorCode::InvalidArgument, "thumbnail request needs 'output'");
    auto source = registry_.create_frame_source(snapshot()->pipeline.indexing);
    const VideoInfo info = source->open(video);
    double t = get_or(request, "time_sec", -1.0);
    if (t < 0) t = info.duration_sec * 0.1;
    CancelToken never;
    auto frames = source->grab({std::max(0.0, t)}, get_or(request, "max_side", 320), never);
    if (frames.empty()) frames = source->grab({0.0}, get_or(request, "max_side", 320), never);
    if (frames.empty()) throw Error(ErrorCode::Decode, "could not decode a frame for the thumbnail");
    write_file_atomic(path_from_utf8(output), encode_jpeg(frames[0].image));
    return Json{{"path", output},
                {"width", frames[0].image.width},
                {"height", frames[0].image.height},
                {"time_sec", frames[0].time_sec},
                {"info", info.to_json()}};
}

Json Engine::list_backends() const {
    Json out = Json::array();
    for (const BackendInfo& b : registry_.list()) {
        out.push_back({{"kind", b.kind}, {"id", b.id}, {"description", b.description}});
    }
    // H.264 encoders this FFmpeg build offers for proxies (Settings -> Proxy -> Encoder).
    for (const std::string& e : available_proxy_encoders()) {
        out.push_back({{"kind", "proxy_encoder"}, {"id", e}, {"description", "FFmpeg encoder " + e}});
    }
    return out;
}

Json Engine::version_info() {
    return Json{{"emai", EMAI_VERSION_STRING},
                {"onnxruntime", Ort::GetVersionString()},
                {"onnxruntime_flavor", EMAI_ORT_FLAVOR_STRING},
                {"onnxruntime_providers", ort_available_providers()},
                {"llama_cpp", EMAI_WITH_LLAMA ? EMAI_LLAMA_TAG_STRING : "disabled"},
                {"whisper_cpp", EMAI_WITH_WHISPER ? EMAI_WHISPER_TAG_STRING : "disabled"},
                {"sentencepiece", EMAI_WITH_SENTENCEPIECE ? "enabled" : "disabled"}};
}

namespace {

double cosine(std::span<const float> a, std::span<const float> b) {
    double ab = 0, aa = 0, bb = 0;
    for (size_t i = 0; i < std::min(a.size(), b.size()); ++i) {
        ab += a[i] * b[i];
        aa += a[i] * a[i];
        bb += b[i] * b[i];
    }
    return (aa > 0 && bb > 0) ? ab / std::sqrt(aa * bb) : 0.0;
}

}  // namespace

Json Engine::validate_model(const fs::path& dir) {
    Json checks = Json::array();
    bool ok = true;
    auto check = [&](const std::string& name, bool passed, const std::string& detail) {
        checks.push_back({{"name", name}, {"ok", passed}, {"detail", detail}});
        ok = ok && passed;
    };
    ModelSpec spec;
    try {
        spec = load_model_spec(Json(path_to_utf8(dir)), "");
        check("manifest", true, spec.id + " (" + spec.role + ", " + spec.backend + ")");
    } catch (const Error& e) {
        check("manifest", false, e.what());
        return Json{{"ok", false}, {"checks", checks}};
    }
    const auto config = snapshot();
    try {
        if (spec.role == roles::kFrameEncoder) {
            auto model = registry_.create_embedding_model(spec, config->runtime);
            // Sessions are created on first use: run both graphs once so loading is really tested.
            const ImageRGB8 probe(64, 64);
            const Matrix image_out = model->encode_images({&probe});
            const Matrix text_out = model->encode_texts({"a photo"});
            check("load", image_out.cols > 0 && image_out.cols == text_out.cols,
                  std::format("image and text graphs run, dim {} / {}", image_out.cols, text_out.cols));
            const fs::path golden_path = dir / "golden.json";
            if (fs::exists(golden_path)) {
                const Json golden = parse_json(read_text_file(golden_path), "golden.json");
                for (const Json& t : get_or<Json>(golden, "texts", Json::array())) {
                    const std::string text = get_or<std::string>(t, "text", "");
                    const auto expected = get_or<std::vector<float>>(t, "embedding", {});
                    const Matrix m = model->encode_texts({text});
                    const double c = cosine(m.row(0), expected);
                    check("text parity: " + text, c > 0.99, std::format("cosine {:.4f}", c));
                }
                for (const Json& im : get_or<Json>(golden, "images", Json::array())) {
                    ImageRGB8 img(get_or(im, "width", 0), get_or(im, "height", 0));
                    const std::string raw = read_binary_file(dir / path_from_utf8(get_or<std::string>(im, "file", "")));
                    if (raw.size() != img.pixels.size()) {
                        check("image parity", false, "golden image has the wrong size");
                        continue;
                    }
                    std::memcpy(img.pixels.data(), raw.data(), raw.size());
                    const auto expected = get_or<std::vector<float>>(im, "embedding", {});
                    const Matrix m = model->encode_images({&img});
                    const double c = cosine(m.row(0), expected);
                    check("image parity: " + get_or<std::string>(im, "file", ""), c > 0.98, std::format("cosine {:.4f}", c));
                }
            } else {
                check("golden", true, "no golden.json; parity not checked");
            }
        } else if (spec.role == roles::kShotDetector) {
            registry_.create_shot_detector(spec, config->runtime);
            check("load", true, "shot detector loaded");
        } else if (spec.role == roles::kTranscriber) {
            const fs::path f = spec.file("model");
            check("file model", fs::exists(f) && fs::file_size(f) > 0, path_to_utf8(f.filename()));
        } else if (spec.role == roles::kSegmenter) {
            auto segmenter = registry_.create_segmenter(spec, config->runtime);
            if (!segmenter) {
                check("load", true, "no segmenter");
            } else {
                ImageRGB8 probe(256, 256);
                for (int y = 64; y < 192; ++y) {
                    for (int x = 64; x < 192; ++x) std::memset(probe.at(x, y), 255, 3);  // a white square
                }
                CancelToken never;
                const auto masks = segmenter->segment(probe, {Box{0.2f, 0.2f, 0.8f, 0.8f}}, 256, never);
                const double coverage = masks.empty() ? 0.0 : masks[0].coverage();
                check("load", !masks.empty() && masks[0].width == 256,
                      std::format("encoder and decoder run, test mask covers {:.0f}%", coverage * 100));
            }
        } else if (spec.role == roles::kVerifier) {
            for (const char* key : {"model", "mmproj"}) {
                const fs::path f = spec.file(key);
                const std::string head = read_binary_file(f).substr(0, 4);
                check(std::string("file ") + key, head == "GGUF", path_to_utf8(f.filename()));
            }
        } else {
            check("role", false, "unknown role '" + spec.role + "'");
        }
    } catch (const Error& e) {
        check("load", false, e.what());
    }
    return Json{{"ok", ok}, {"model", spec.to_json()}, {"checks", checks}};
}

}  // namespace emai
