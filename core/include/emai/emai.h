/*
 * Easy MAM AI core - stable C ABI.
 *
 * Conventions
 *  - All strings are UTF-8. Requests and results are JSON (schemas: docs/c-api.md).
 *  - Every `char*` returned by the library, including the event strings passed
 *    to callbacks, is owned by the caller and must be released with
 *    emai_string_free(). This allows asynchronous consumers (Dart's
 *    NativeCallable.listener) to read events after the callback returns.
 *  - Synchronous calls return an envelope: {"ok": true, ...} or
 *    {"ok": false, "error": {"code": "...", "message": "..."}}.
 *  - Jobs (index, query, analyze, image, search, generate, transcribe) run on engine threads. Callbacks are invoked from those
 *    threads. Each job emits exactly one terminal event: "done", "error" or
 *    "cancelled".
 */
#ifndef EMAI_H
#define EMAI_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#if defined(EMAI_BUILDING_LIBRARY)
#define EMAI_API __declspec(dllexport)
#else
#define EMAI_API __declspec(dllimport)
#endif
#else
#define EMAI_API __attribute__((visibility("default")))
#endif

#define EMAI_ABI_VERSION 7

typedef struct emai_engine emai_engine;
typedef int64_t emai_job_id;

/* Job event callback. `event_json` must be released with emai_string_free(). */
typedef void (*emai_event_callback)(emai_job_id job, char* event_json, void* user_data);

/* Log callback. level: 0 debug, 1 info, 2 warn, 3 error. `message` must be released with emai_string_free(). */
typedef void (*emai_log_callback)(int32_t level, char* message, void* user_data);

EMAI_API int32_t emai_abi_version(void);

/* {"emai": "...", "onnxruntime": "...", "llama_cpp": "...", ...} */
EMAI_API char* emai_version_info(void);

/* Create an engine from a JSON config. Returns NULL on failure and, when
 * `error_json` is not NULL, stores an error envelope there. */
EMAI_API emai_engine* emai_engine_create(const char* config_json, char** error_json);
EMAI_API void emai_engine_destroy(emai_engine* engine);

/* Replace the configuration. Returns an envelope. */
EMAI_API char* emai_engine_reconfigure(emai_engine* engine, const char* config_json);

/* Envelope with {"backends": [{"kind", "id", "description"}]} */
EMAI_API char* emai_list_backends(emai_engine* engine);

/* Envelope with {"info": {...}} describing the video. */
EMAI_API char* emai_probe_video(emai_engine* engine, const char* video_path);

/* Request {"video", "time_sec", "max_side", "output"}; envelope with {"path", "width", "height", "info"}. */
EMAI_API char* emai_extract_thumbnail(emai_engine* engine, const char* request_json);

/* Envelope with {"report": {"ok", "checks": [...]}} for a model folder. */
EMAI_API char* emai_validate_model(emai_engine* engine, const char* model_dir);

/* Start jobs. Return a job id (> 0), or -1 when `engine` is NULL. Request
 * errors are reported as an "error" event. */
EMAI_API emai_job_id emai_index_video(emai_engine* engine, const char* request_json, emai_event_callback callback,
                                      void* user_data);
EMAI_API emai_job_id emai_query(emai_engine* engine, const char* request_json, emai_event_callback callback,
                                void* user_data);

/* "Describe everything": request {"video", "depth": "quick|standard|deep", "stages": [...]}.
 * Emits "annotation" events as the time-coded script is extracted. Needs an indexed video. */
EMAI_API emai_job_id emai_analyze_video(emai_engine* engine, const char* request_json, emai_event_callback callback,
                                        void* user_data);
/* Still images: request {"image", "depth": "quick|standard|deep", "force"}. Tags, a full description,
 * located objects with boxes and (with a segmenter model) pixel masks; read back with emai_get_analysis
 * ({"video": <image path>}). */
EMAI_API emai_job_id emai_analyze_image(emai_engine* engine, const char* request_json, emai_event_callback callback,
                                        void* user_data);
/* Library-wide hybrid search: request {"query", "videos": [...], "kinds": [...], "visual", "limit"}. */
EMAI_API emai_job_id emai_search(emai_engine* engine, const char* request_json, emai_event_callback callback,
                                 void* user_data);

/* ---- assistant: free-form generation and speech to text --------------------------------------
 * Both run on a lane of their own (never behind indexing or a search) and are cancelled with
 * emai_job_cancel(). */

/* Free-form generation with the language model (models.verifier: Qwen3.5, Qwen3-VL, ...).
 * Request {"prompt", "system", "history": [{"role": "user|assistant", "content"}],
 *          "image": "<path>" (the model sees it before the prompt),
 *          "json": bool (answer is a JSON object or array), "schema": {JSON Schema the answer follows},
 *          "grammar": "<GBNF>", "max_tokens" (1024), "temperature" (0.7; <= 0 greedy), "top_p" (0.9),
 *          "top_k" (40), "repeat_penalty" (1.05), "seed", "think": bool (let reasoning models think
 *          first; the reasoning is not streamed), "model": <model folder or spec instead of the verifier>}.
 * Streams {"type": "text", "text": <next piece of the answer>} events (complete UTF-8);
 * the result is {"text", "tokens", "prompt_tokens", "finish": "stop|length", "model"}.
 * Error code "unsupported" when no language model is configured. */
EMAI_API emai_job_id emai_generate(emai_engine* engine, const char* request_json, emai_event_callback callback,
                                   void* user_data);

/* Speech to text with the transcriber model (models.transcriber: Whisper).
 * `pcm`: `n_samples` 16 kHz mono float samples in [-1, 1], copied before the call returns; or
 * NULL / 0 with request "audio": "<path>" (any audio or video file).
 * Request {"audio", "language": "auto" | ISO code}.
 * Result {"segments": [{"start", "end", "text"}] (seconds), "language" (detected for "auto"),
 * "duration_sec", "model"}. Error code "unsupported" when no speech model is configured. */
EMAI_API emai_job_id emai_transcribe(emai_engine* engine, const char* request_json, const float* pcm,
                                     int64_t n_samples, emai_event_callback callback, void* user_data);

/* What the assistant can use, from the configuration (no model is loaded): envelope with
 * {"generate": {"model", "vision"} | null, "transcribe": {"model"} | null}. */
EMAI_API char* emai_assist_info(emai_engine* engine);

/* Request {"video"}; envelope with {"analysis": {...} | null}. */
EMAI_API char* emai_get_analysis(emai_engine* engine, const char* request_json);

/* Cache keys. Results are cached per media under a key, by default the content
 * fingerprint of the file (size + first and last MiB), computed from the file on each
 * request. Every request that names media ("video" / "image", search "videos" entries as
 * {"path", "key"}) also accepts "key": the cache is then used without reading the file
 * for it (keys are 1-64 characters of [A-Za-z0-9._-]; media without a file of its own,
 * like a Photos asset, may use any stable key). Index, analyze and image results carry
 * the key as "fingerprint". */
/* Request {"video"}; envelope with {"key"}: the fingerprint of the file. */
EMAI_API char* emai_media_key(emai_engine* engine, const char* request_json);
/* Request {"key"}; deletes everything cached for it (index, analysis, proxy). Envelope
 * with {"removed": bool}. */
EMAI_API char* emai_forget(emai_engine* engine, const char* request_json);

/* Give memory back now instead of waiting for the idle timers (runtime.memory):
 * level 0 returns freed heap to the OS, 1 also releases idle models' working
 * buffers and caches, 2 also unloads idle models. Models used by running jobs
 * are not touched. Envelope with {"rss_before", "rss_after", "released": [...]}. */
EMAI_API char* emai_engine_trim(emai_engine* engine, int32_t level);

/* Envelope with {"rss_bytes", "physical_bytes", "device_bytes", "available_bytes", "budget_bytes",
 * "paused", "models": [{"role", "id", "bytes", "state": "active|ready|light", "idle_sec"}], "cache": {...}}.
 * physical_bytes is the memory this process may use (on iOS the per-app limit);
 * available_bytes is null where the system has no per-app limit. */
EMAI_API char* emai_memory_info(emai_engine* engine);

/* Pause (1) or resume (0) all work: running and queued jobs wait at their next safe
 * point (between model runs, so no GPU work is in flight) until resumed. Used when a
 * mobile app leaves the foreground. Jobs can still be cancelled while paused. */
EMAI_API void emai_engine_set_paused(emai_engine* engine, int32_t paused);

/* Request cancellation. Returns 1 if the job was found, 0 otherwise. */
EMAI_API int32_t emai_job_cancel(emai_engine* engine, emai_job_id job);

/* Install a process-wide log callback (NULL restores stderr logging). */
EMAI_API void emai_set_log_callback(emai_log_callback callback, int32_t min_level, void* user_data);

EMAI_API void emai_string_free(char* str);

#ifdef __cplusplus
}
#endif

#endif /* EMAI_H */
