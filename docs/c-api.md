# C API (`core/include/emai/emai.h`)

A small, stable ABI (`EMAI_ABI_VERSION 6`). All strings are UTF-8 JSON. Every
`char*` returned by the library, including event strings passed to callbacks,
must be released with `emai_string_free()`.

## Functions

| Function | Returns |
|---|---|
| `emai_abi_version()` | `3` |
| `emai_version_info()` | `{"emai","onnxruntime","onnxruntime_providers":[...],"llama_cpp","whisper_cpp","sentencepiece"}` |
| `emai_engine_create(config_json, &error_json)` | handle or `NULL` (+ error envelope) |
| `emai_engine_destroy(engine)` | cancels jobs, joins threads |
| `emai_engine_reconfigure(engine, config_json)` | envelope |
| `emai_list_backends(engine)` | envelope `{"backends":[{"kind","id","description"}]}` |
| `emai_probe_video(engine, path)` | envelope `{"info": VideoInfo}` |
| `emai_extract_thumbnail(engine, request)` | envelope `{"path","width","height","time_sec","info"}` |
| `emai_validate_model(engine, dir)` | envelope `{"report":{"ok","model","checks":[{"name","ok","detail"}]}}` |
| `emai_index_video(engine, request, cb, user)` | job id (events via `cb`) |
| `emai_query(engine, request, cb, user)` | job id |
| `emai_analyze_video(engine, request, cb, user)` | job id; writes the video script |
| `emai_search(engine, request, cb, user)` | job id; library-wide search |
| `emai_get_analysis(engine, request)` | envelope `{"analysis": Analysis \| null}` |
| `emai_media_key(engine, request)` | `{"video"}`; envelope `{"key"}`, the file's cache key (content fingerprint) |
| `emai_forget(engine, request)` | `{"key"}`; deletes everything cached for it (index, analysis, proxy); envelope `{"removed": bool}` |
| `emai_job_cancel(engine, job)` | `1` if found |
| `emai_engine_trim(engine, level)` | envelope `{"rss_before","rss_after","released":[...]}`; 0 = heap, 1 = + idle models' buffers and caches, 2 = + unload idle models |
| `emai_memory_info(engine)` | envelope `{"rss_bytes","physical_bytes","device_bytes","available_bytes","budget_bytes","paused","models":[{"role","id","bytes","state","idle_sec"}],"cache":{...}}`. `physical_bytes` is the memory the process may use: installed memory on desktops, the per-app limit on iOS (footprint + `os_proc_available_memory`). `available_bytes` is null where there is no per-app limit. |
| `emai_engine_set_paused(engine, paused)` | 1 pauses, 0 resumes. Running and queued jobs wait at their next safe point (between model runs, so no GPU work is in flight). Cancelling still works while paused. Mobile apps pause when they leave the foreground. |
| `emai_set_log_callback(cb, min_level, user)` | — |

**Envelope:** `{"ok": true, ...}` or `{"ok": false, "error": {"code", "message"}}`.

**Error codes:** `invalid_argument`, `not_found`, `io`, `decode`, `model`,
`unsupported`, `not_indexed`, `cancelled`, `internal`.

## Engine config

```json
{
  "cache_dir": "/path/cache",
  "resources_dir": "/path/resources",
  "log_level": "info",
  "runtime": { "onnx_providers": ["auto"], "onnx_threads": 0, "llama_threads": 0, "llama_gpu_layers": null,
               "memory": { "keep_warm_sec": 900, "context_idle_sec": 60, "budget_mb": 0, "index_cache_mb": 256 } },
  "models": {
    "frame_encoder": "/models/siglip2-base-p16-224",
    "shot_detector": { "backend": "histogram", "params": { "threshold": 0.35 } },
    "verifier": "/models/qwen3-vl-4b-instruct-q4_k_m",
    "transcriber": "/models/whisper-small"
  },
  "pipeline": { "…": "same schema as config/pipeline.defaults.json" }
}
```

A model can be given as a folder containing `model.json`, or as an inline spec
(`{"backend", "params"}`). `null` means none.

## Jobs

**Index request:** `{"video": "/path.mp4", "force": false, "rebuild_proxy": false, "pipeline": {…optional overrides}}`

The index result also has `proxy` (`{"path", "width", "height", "fps", "bytes", "encoder", "has_audio", "status"}` or
null), `proxy_status` (`built`, `cached`, `not_needed`, `disabled`) and `decoded_from` (`proxy` or `original`).
Progress stage `proxy` reports the proxy build.

**Query request:** `{"video": "/path.mp4", "query": "a red car | red vehicle", "verify": true, "pipeline": {…}}`

Events (one JSON object per callback):

| `type` | Payload |
|---|---|
| `progress` | `stage` (`preparing`, `proxy`, `indexing`, `saving`, `scoring`, `loading_verifier`, `verifying`), `fraction`, optional `frames` / `done` / `total` |
| `scores` | `times[]`, `probs[]`, `smoothed[]` (≤ 1500 points, max-pooled) |
| `segments` | `phase: "candidates"`, `segments[]` |
| `segment` | `segment` (after verification) |
| `warning` | `message` |
| `log` | `level` (`debug`, `info`, `warn`, `error`), `message`: a core log line written while this job ran (also sent to the global log callback) |
| `done` | `result` (index: `fingerprint`, `info`, `frames`, `shots`, `cuts[]`, `thumbnails[]`, `cached`; query: `query`, `segments[]`, `stats`, `verified`) |
| `error` | `code`, `message` |
| `cancelled` | — |

**Segment:** `{"id","start","end","confidence","peak","status":"candidate|verified|rejected","caption"?,"verifier_confidence"?,"refined"}`

## Still images

**Image request** (`emai_analyze_image`): `{"image": "/path.jpg", "depth": "quick|standard|deep", "force": false}`

JPEG, PNG, WebP, TIFF, BMP and GIF (first frame) are decoded upright (EXIF orientation). The job
embeds the image (visual search), asks the vision-language model for a full description and, unless
the depth is `quick`, for every notable object with a box (`bbox_2d`, Qwen-VL's 0-1000 grounding
format), then cuts each object's exact outline with the segmenter (`models.segmenter`, SAM 2.1).
Without a description, vocabulary tags stand in for it.

Events: `progress` (`decoding`, `embedding`, `tags`, `loading_describer`, `describing`,
`loading_segmenter`, `masking`), `annotation`, `warning`, `log`, and the terminal event. The result is
`{"image", "fingerprint", "info" (with "is_image": true and the upright size), "depth", "stages",
"counts", "analysis", "elapsed_sec"}`; `emai_get_analysis` with `{"video": <image path>}` reads it back.

Objects are annotations of kind `object` with `data`:
`{"box": [x0, y0, x1, y1] (0..1), "mask": {"width", "height", "rle": [...], "score"}}`. The mask is a
run-length encoding of the row-major pixels starting with a run of 0s (`[3, 2, 5]` = 3 off, 2 on,
5 off), stored at up to `images.mask_max_side` (1024) on the long side with the image's aspect ratio.
Search hits carry `"media": "image" | "video"`, and a match's `annotation` names the object that matched.

## Video script (analysis)

**Analyze request:** `{"video": "/path.mp4", "depth": "quick|standard|deep", "stages": ["tags", "speech", "scenes"], "language": "auto"}`

The video must be indexed. Each stage uses its model: `tags` the frame encoder
(over the cached embeddings), `speech` the transcriber, `scenes` the verifier's
vision-language model. A stage whose model is not configured is skipped with a
`warning` and keeps its previous annotations; stages that run replace theirs.
Results are stored in `<cache>/<fingerprint>/analysis.json`, and a cancelled
job keeps what it finished.

Additional events: `progress` stages `tags`, `loading_transcriber`, `audio`,
`speech`, `loading_describer`, `scenes` (with `done` / `total`), and
`annotation` with one `annotation` as soon as it is extracted.

**Annotation:**

```json
{"id": "scenes-3", "kind": "scene|speech|tag|safety", "source": "scenes|speech|tags",
 "start": 12.0, "end": 21.5, "confidence": 1.0, "text": "Two teams play soccer …",
 "label": "alcohol", "category": "soccer", "keywords": ["manchester united", "2-1"],
 "data": {"summary", "setting", "actions", "people", "animals", "objects", "text",
          "sport", "teams", "score", "safety", "tags"}}
```

`label` is set for tags and safety flags (`revealing_clothing`, `nudity`,
`alcohol`, `smoking`, `violence`, `weapon`, `blood`, `drugs`); `data` only for
scenes. **Analysis** (the `done` result's `analysis` and `emai_get_analysis`):
`{"depth", "encoder", "stages", "annotations": [...], "keywords": [{"keyword", "count", "first"}]}`.

## Library search

**Search request:** `{"query": "horse running | galloping", "videos": ["/a.mp4", …], "kinds": ["scene", "speech", "tag", "safety", "visual"], "visual": true, "lexical": true, "all": false, "limit": 100, "min_score": 0.05}`

`videos` defaults to every cached file that still exists; with `"all": true` every analysed
or indexed file in the cache is searched without touching the files (the hits' paths are
the ones recorded; map them by `key`). `kinds` defaults to all. `"lexical": false` skips
the scripts' text, for a client that searches the text itself (the app keeps it in a
full-text index) and asks the engine only for visual matches. Works without a frame
encoder (then only the script is searched).

What a search needs of each file (its kind and length, shot cuts, frame embeddings in
half precision and their similarity to the background prompts) is kept in memory after
the first search and follows the cache as jobs write to it, so searches read no files.
Images always stay; video embeddings beyond `runtime.memory.index_cache_mb` are read per
search. Query text is encoded on the CPU (milliseconds), never waiting for a GPU or for
frame encoding in progress.

**Result:** `{"query", "terms", "hits": [...], "videos_searched", "annotations_searched"}` with

```json
{"video": "/a.mp4", "key": "5c1f…", "media": "video", "start": 60.0, "end": 75.0, "score": 0.82, "lexical": 0.8, "visual": 0.1,
 "sources": ["scene", "visual"], "title": "A horse gallops across a field.",
 "matches": [{"kind", "text", "annotation", "start", "end", "score"}]}
```

## Cache keys

Results are cached per media under a key: by default the content fingerprint of the
file (FNV-1a over its size and first and last MiB), computed from the file on every
request. Every request that names media also accepts `"key"`:

- `index`, `query`, `analyze` and `get_analysis`: `{"video", "key"}`
- `analyze_image`: `{"image", "key"}`
- `search`: `"videos"` entries may be `{"path", "key"}`; hits name the given path

With a key, the cache is used without reading the file to identify it. A library can
store each file's key once (`emai_media_key`, or the `fingerprint` of index, analyze and
image results) instead of hashing every file on each search. Media without a file of its
own, such as a Photos asset that is exported only while it is being analysed, can use any
stable key. Keys are 1-64 characters of `[A-Za-z0-9._-]`. `emai_forget` deletes a key's
cached data once its file is gone.
