#pragma once

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <thread>

#include "config/engine_config.h"
#include "embed/text_cache.h"
#include "index/data_cache.h"
#include "index/search_index.h"
#include "pipeline/context.h"
#include "pipeline/events.h"
#include "registry/registry.h"

namespace emai {

using JobId = int64_t;

// Facade over the whole core: owns configuration, the backend registry, loaded
// models and the job queues. Thread-safe. Long operations run as jobs that
// report through an EventSink; exactly one terminal event ends every job.
class Engine {
public:
    explicit Engine(const EngineConfig& config, BackendRegistry registry = BackendRegistry::with_builtins());
    ~Engine();
    Engine(const Engine&) = delete;
    Engine& operator=(const Engine&) = delete;

    // Swap configuration; running jobs keep the snapshot they started with.
    void reconfigure(const EngineConfig& config);

    VideoInfo probe(const fs::path& video);
    // {"video", "time_sec", "max_side", "output"} -> writes a JPEG, returns {"path", "width", "height"}.
    Json extract_thumbnail(const Json& request);
    // Checks a model folder: manifest, files, loadability and golden parity vectors.
    Json validate_model(const fs::path& dir);
    Json list_backends() const;
    static Json version_info();

    JobId start_index(const Json& request, EventSink sink);
    JobId start_query(const Json& request, EventSink sink);
    JobId start_analyze(const Json& request, EventSink sink);
    JobId start_search(const Json& request, EventSink sink);
    // {"image", "depth", "force"}: tags, description, located objects and their masks.
    JobId start_image(const Json& request, EventSink sink);
    // Assistant requests (see pipeline/assist_job.h), on a lane of their own so they never
    // wait behind indexing or a library search.
    JobId start_generate(const Json& request, EventSink sink);
    JobId start_transcribe(const Json& request, std::vector<float> pcm, EventSink sink);
    // What the assistant can use, from the configuration (nothing is loaded):
    // {"generate": {"model", "vision"} | null, "transcribe": {"model"} | null}
    Json assist_info() const;
    // {"video"} -> the stored analysis document, or null when the video was never analyzed.
    Json get_analysis(const Json& request);  // {"video", "key"?}
    // The cache key (content fingerprint) of {"video"}; requests may pass it back as "key".
    std::string media_key_of(const Json& request);
    // Deletes everything cached for {"key"} (index, analysis, proxy). False when nothing was cached.
    bool forget(const Json& request);
    bool cancel(JobId id);
    // A job that immediately fails with `error` (used for malformed requests).
    JobId start_failed(const Error& error, EventSink sink);

    // Give memory back without waiting for the idle timers:
    //   0 - return freed heap to the OS
    //   1 - also release idle models' working buffers and the data caches
    //   2 - also unload every idle model (the next job loads it again)
    // Models in use by a running job are never touched. Returns {rss_before, rss_after, released[]}.
    Json trim(int level);
    // {rss_bytes, physical_bytes, budget_bytes, models: [{role, id, bytes, state, idle_sec}], cache: {...}}
    Json memory_info() const;

    // Paused: every job waits at its next safe point (no model work runs) until resumed.
    // Used by mobile apps leaving the foreground and on thermal limits. Cancel still works.
    void set_paused(bool paused) { pause_->set(paused); }
    bool paused() const { return pause_->paused(); }

private:
    class Lane;
    struct JobState {
        std::shared_ptr<CancelToken> cancel;
    };

    // One loaded model per role. Jobs get a lease (a shared_ptr whose release
    // stamps last_used); the model is "active" while any lease is alive.
    template <class T>
    struct ModelSlot {
        const char* role = "";
        std::string key;  // spec + settings the model was created with
        std::string id;
        std::shared_ptr<T> model;
        int64_t bytes = 0;  // estimated resident size (model files)
        std::chrono::steady_clock::time_point last_used{};
        bool light = false;     // working buffers released
        std::mutex load_mutex;  // serializes (re)loading this role
    };
    template <class T>
    std::shared_ptr<T> acquire(ModelSlot<T>& slot, const std::string& key, const ModelSpec& spec,
                               const EngineConfig& config, const std::function<std::shared_ptr<T>()>& create);
    template <class T>
    std::shared_ptr<T> lease(ModelSlot<T>& slot);
    // Unload idle models (largest first) until `needed` more bytes fit the budget; caller holds models_mutex_.
    void make_room(int64_t needed, const void* exclude, const EngineConfig& config, std::vector<std::shared_ptr<void>>& doomed);
    template <class F>
    void for_each_slot(F&& f);
    template <class F>
    void for_each_slot(F&& f) const;
    void janitor_loop();
    // Idle transitions; level: -1 = timers only, 1 = release buffers now, 2 = unload now. Returns released ids.
    std::vector<std::string> sweep(int level);
    int64_t budget_bytes(const EngineConfig& config) const;

    JobId enqueue(Lane& lane, const Json& request, EventSink sink,
                  std::function<Json(const Json&, const JobContext&, const EventSink&, const CancelToken&)> run);
    JobContext make_context(const std::shared_ptr<const EngineConfig>& config, const Json& request);
    std::shared_ptr<IEmbeddingModel> encoder_for(const EngineConfig& config);
    std::shared_ptr<IVerifier> verifier_for(const EngineConfig& config);
    std::shared_ptr<IVerifier> generator_for(const EngineConfig& config, const Json& model);
    std::shared_ptr<ITranscriber> transcriber_for(const EngineConfig& config);
    std::shared_ptr<ISegmenter> segmenter_for(const EngineConfig& config);
    std::shared_ptr<const EngineConfig> snapshot() const;

    BackendRegistry registry_;
    std::shared_ptr<PauseGate> pause_ = std::make_shared<PauseGate>();
    mutable std::mutex config_mutex_;
    std::shared_ptr<const EngineConfig> config_;

    mutable std::mutex models_mutex_;
    ModelSlot<IEmbeddingModel> encoder_;
    ModelSlot<IVerifier> verifier_;
    ModelSlot<IVerifier> generator_;  // a language model other than the verifier, asked for by a request
    ModelSlot<ITranscriber> transcriber_;
    ModelSlot<ISegmenter> segmenter_;
    TextEmbeddingCache text_cache_;
    DataCache data_cache_;
    SearchIndex search_index_;

    std::mutex janitor_mutex_;
    std::condition_variable janitor_cv_;
    bool janitor_stop_ = false;
    std::thread janitor_;

    std::mutex jobs_mutex_;
    std::map<JobId, JobState> jobs_;
    std::atomic<JobId> next_id_{1};

    std::unique_ptr<Lane> index_lane_;
    std::unique_ptr<Lane> query_lane_;
    std::unique_ptr<Lane> assist_lane_;
};

}  // namespace emai
