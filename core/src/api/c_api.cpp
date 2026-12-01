// C ABI wrapper around emai::Engine. No C++ exception ever crosses this boundary.

#include "emai/emai.h"

#include <cstdlib>
#include <cstring>
#include <atomic>
#include <memory>
#include <thread>
#include <vector>

#include "common/error.h"
#include "common/log.h"
#include "config/engine_config.h"
#include "engine/engine.h"

struct emai_engine {
    std::unique_ptr<emai::Engine> engine;
};

namespace {

using emai::Json;

char* dup_string(const std::string& s) {
    char* out = static_cast<char*>(std::malloc(s.size() + 1));
    if (!out) return nullptr;
    std::memcpy(out, s.data(), s.size());
    out[s.size()] = '\0';
    return out;
}

char* ok_envelope(Json payload = Json::object()) {
    payload["ok"] = true;
    return dup_string(payload.dump());
}

char* error_envelope(emai::ErrorCode code, const std::string& message) {
    return dup_string(Json{{"ok", false}, {"error", {{"code", emai::to_string(code)}, {"message", message}}}}.dump());
}

// Run `fn`, converting any exception into an error envelope.
template <class Fn>
char* guarded(Fn&& fn) {
    try {
        return fn();
    } catch (const emai::Error& e) {
        return error_envelope(e.code(), e.what());
    } catch (const std::exception& e) {
        return error_envelope(emai::ErrorCode::Internal, e.what());
    } catch (...) {
        return error_envelope(emai::ErrorCode::Internal, "unknown error");
    }
}

Json parse_request(const char* json) {
    if (!json) throw emai::Error(emai::ErrorCode::InvalidArgument, "request is NULL");
    return emai::parse_json(json, "request");
}

template <class Start>
emai_job_id start_job(emai_engine* engine, const char* request_json, emai_event_callback cb, void* user, Start start) {
    if (!engine || !engine->engine) return -1;
    // The sink needs the job id before the first event can fire; publish it through
    // a shared atomic that is set right after enqueueing (events wait for it).
    auto id = std::make_shared<std::atomic<emai_job_id>>(0);
    auto ready = std::make_shared<std::atomic<bool>>(false);
    emai::EventSink sink = [cb, user, id, ready](const Json& event) {
        while (!ready->load(std::memory_order_acquire)) std::this_thread::yield();
        if (cb) cb(id->load(), dup_string(event.dump()), user);
    };
    emai_job_id job;
    try {
        job = start(*engine->engine, parse_request(request_json), sink);
    } catch (const emai::Error& e) {
        job = engine->engine->start_failed(e, sink);  // malformed request: report it as the job's error event
    }
    id->store(job);
    ready->store(true, std::memory_order_release);
    return job;
}

}  // namespace

extern "C" {

int32_t emai_abi_version(void) { return EMAI_ABI_VERSION; }

char* emai_version_info(void) {
    return guarded([] { return dup_string(emai::Engine::version_info().dump()); });
}

emai_engine* emai_engine_create(const char* config_json, char** error_json) {
    if (error_json) *error_json = nullptr;
    try {
        const emai::EngineConfig config = emai::EngineConfig::from_json(parse_request(config_json));
        auto* handle = new emai_engine();
        handle->engine = std::make_unique<emai::Engine>(config);
        return handle;
    } catch (const emai::Error& e) {
        if (error_json) *error_json = error_envelope(e.code(), e.what());
    } catch (const std::exception& e) {
        if (error_json) *error_json = error_envelope(emai::ErrorCode::Internal, e.what());
    }
    return nullptr;
}

void emai_engine_destroy(emai_engine* engine) { delete engine; }

char* emai_engine_reconfigure(emai_engine* engine, const char* config_json) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        engine->engine->reconfigure(emai::EngineConfig::from_json(parse_request(config_json)));
        return ok_envelope();
    });
}

char* emai_list_backends(emai_engine* engine) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(Json{{"backends", engine->engine->list_backends()}});
    });
}

char* emai_probe_video(emai_engine* engine, const char* video_path) {
    return guarded([&] {
        if (!engine || !video_path) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine or path is NULL");
        return ok_envelope(Json{{"info", engine->engine->probe(emai::path_from_utf8(video_path)).to_json()}});
    });
}

char* emai_extract_thumbnail(emai_engine* engine, const char* request_json) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(engine->engine->extract_thumbnail(parse_request(request_json)));
    });
}

char* emai_validate_model(emai_engine* engine, const char* model_dir) {
    return guarded([&] {
        if (!engine || !model_dir) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine or path is NULL");
        return ok_envelope(Json{{"report", engine->engine->validate_model(emai::path_from_utf8(model_dir))}});
    });
}

emai_job_id emai_index_video(emai_engine* engine, const char* request_json, emai_event_callback callback,
                             void* user_data) {
    return start_job(engine, request_json, callback, user_data,
                     [](emai::Engine& e, const Json& r, emai::EventSink s) { return e.start_index(r, std::move(s)); });
}

emai_job_id emai_query(emai_engine* engine, const char* request_json, emai_event_callback callback, void* user_data) {
    return start_job(engine, request_json, callback, user_data,
                     [](emai::Engine& e, const Json& r, emai::EventSink s) { return e.start_query(r, std::move(s)); });
}

emai_job_id emai_analyze_video(emai_engine* engine, const char* request_json, emai_event_callback callback,
                               void* user_data) {
    return start_job(engine, request_json, callback, user_data,
                     [](emai::Engine& e, const Json& r, emai::EventSink s) { return e.start_analyze(r, std::move(s)); });
}

emai_job_id emai_analyze_image(emai_engine* engine, const char* request_json, emai_event_callback callback,
                               void* user_data) {
    return start_job(engine, request_json, callback, user_data,
                     [](emai::Engine& e, const Json& r, emai::EventSink s) { return e.start_image(r, std::move(s)); });
}

emai_job_id emai_search(emai_engine* engine, const char* request_json, emai_event_callback callback, void* user_data) {
    return start_job(engine, request_json, callback, user_data,
                     [](emai::Engine& e, const Json& r, emai::EventSink s) { return e.start_search(r, std::move(s)); });
}

emai_job_id emai_generate(emai_engine* engine, const char* request_json, emai_event_callback callback,
                          void* user_data) {
    return start_job(engine, request_json, callback, user_data,
                     [](emai::Engine& e, const Json& r, emai::EventSink s) { return e.start_generate(r, std::move(s)); });
}

emai_job_id emai_transcribe(emai_engine* engine, const char* request_json, const float* pcm, int64_t n_samples,
                            emai_event_callback callback, void* user_data) {
    // Copied here: the caller may free its buffer as soon as this returns.
    std::vector<float> samples;
    if (pcm && n_samples > 0) samples.assign(pcm, pcm + n_samples);
    return start_job(engine, request_json, callback, user_data,
                     [&samples](emai::Engine& e, const Json& r, emai::EventSink s) {
                         return e.start_transcribe(r, std::move(samples), std::move(s));
                     });
}

char* emai_assist_info(emai_engine* engine) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(engine->engine->assist_info());
    });
}

char* emai_get_analysis(emai_engine* engine, const char* request_json) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(Json{{"analysis", engine->engine->get_analysis(parse_request(request_json))}});
    });
}

char* emai_media_key(emai_engine* engine, const char* request_json) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(Json{{"key", engine->engine->media_key_of(parse_request(request_json))}});
    });
}

char* emai_forget(emai_engine* engine, const char* request_json) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(Json{{"removed", engine->engine->forget(parse_request(request_json))}});
    });
}

char* emai_engine_trim(emai_engine* engine, int32_t level) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(engine->engine->trim(level));
    });
}

void emai_engine_set_paused(emai_engine* engine, int32_t paused) {
    if (engine) engine->engine->set_paused(paused != 0);
}

char* emai_memory_info(emai_engine* engine) {
    return guarded([&] {
        if (!engine) throw emai::Error(emai::ErrorCode::InvalidArgument, "engine is NULL");
        return ok_envelope(engine->engine->memory_info());
    });
}

int32_t emai_job_cancel(emai_engine* engine, emai_job_id job) {
    if (!engine || !engine->engine) return 0;
    return engine->engine->cancel(job) ? 1 : 0;
}

void emai_set_log_callback(emai_log_callback callback, int32_t min_level, void* user_data) {
    emai::Log::set_level(static_cast<emai::LogLevel>(min_level < 0 ? 0 : (min_level > 4 ? 4 : min_level)));
    if (!callback) {
        emai::Log::set_sink(nullptr);
        return;
    }
    emai::Log::set_sink([callback, user_data](emai::LogLevel level, std::string_view message) {
        callback(static_cast<int32_t>(level), dup_string(std::string(message)), user_data);
    });
}

void emai_string_free(char* str) { std::free(str); }

}  // extern "C"
