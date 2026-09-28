# Configuration

There are three layers, and each one can be changed without touching code:

1. **Build time.** CMake options choose the third-party libraries and their versions, all pinned in `core/cmake/Dependencies.cmake`.
2. **Models.** `config/models.catalog.json` plus a `model.json` in each model folder.
3. **Runtime.** The app's `settings.json`, which is merged over `config/pipeline.defaults.json` and passed to the engine.

## 1. Build options (`core/`)

| Option | Default | Purpose |
|---|---|---|
| `EMAI_ORT_VERSION` | `1.30.0` | ONNX Runtime release to download |
| `EMAI_ORT_FLAVOR` | `cpu` | `cpu`, `cuda` (Linux/Windows) or `directml` (Windows, NuGet) |
| `ONNXRUNTIME_ROOT` | — | use your own ORT build (TensorRT, OpenVINO, QNN …) |
| `EMAI_WITH_LLAMA` | `ON` | build the llama.cpp verifier |
| `EMAI_LLAMA_TAG` | `b11168` | llama.cpp version |
| `GGML_CUDA` / `GGML_METAL` / `GGML_VULKAN` | Metal on Apple | llama.cpp GPU backend |
| `GGML_NATIVE` | `OFF` | `ON` optimizes for the build machine's CPU (not portable) |
| `EMAI_WITH_SENTENCEPIECE` | `ON` | SentencePiece tokenizer (SigLIP 2) |
| `EMAI_WITH_WHISPER` | `ON` | whisper.cpp speech transcriber (shares llama.cpp's ggml) |
| `EMAI_WHISPER_TAG` | `v1.9.4` | whisper.cpp version |
| `FFMPEG_ROOT` | — | FFmpeg dev package when pkg-config is unavailable (Windows) |
| `EMAI_USE_SYSTEM_DEPS` | `OFF` | use system json/sentencepiece/doctest via `find_package` |
| `EMAI_BUILD_TESTS`, `EMAI_BUILD_CLI` | `ON` when top-level | tests and `emai_cli` |

Flutter builds pass extra options through the environment:
`EMAI_CORE_CMAKE_ARGS="-DEMAI_ORT_FLAVOR=cuda -DGGML_CUDA=ON" flutter build linux`.

On machines that cannot reach GitHub during the build, media_kit's static
mimalloc can be disabled with `EMAI_MEDIA_KIT_MIMALLOC=OFF flutter build linux`.

## 2. Models

See [`models.md`](models.md). In short, the active model per role is a folder
path. The folder's `model.json` names the backend and all of its parameters,
so a new model of an existing kind needs no code.

## 3. Runtime settings (`settings.json`)

The file lives in the app's data folder (Settings → Storage → *Open*) and can
be edited by hand. Keys the app does not know are kept.

```json
{
  "theme": "system",
  "active_models": { "frame_encoder": "siglip2-base-p16-224", "verifier": "qwen3-vl-4b-instruct-q4_k_m",
                     "transcriber": "whisper-large-v3-turbo-q5_0", "segmenter": "sam2.1-hiera-tiny",
                     "shot_detector": "histogram" },
  "onnx_provider": "auto",
  "threads": 0,
  "gpu_layers": null,
  "auto_index": true,
  "default_mode": "fast",
  "auto_analyze": true,
  "default_depth": "standard",
  "speech_language": "auto",
  "keep_models_minutes": 15,
  "memory_limit_gb": 0,
  "proxy_preview": true,
  "exact_results": false,
  "log_level": "info",
  "pipeline": { "smoothing": { "window_sec": 4 } }
}
```

### Proxies

Each video can get a lightweight MP4 copy, called a proxy, which is enabled by default at 480p. It is:

- H.264 with a keyframe every second and no B-frames;
- at most 30 fps;
- with AAC audio;
- timed exactly like the original.

It is made once, while the video is indexed. After that, indexing, scene
descriptions, speech and search verification decode the proxy instead of the
original, and the workspace plays it, with a switch back to the original.

On a 20 s 4K60 HEVC clip in software:

| | Original | Proxy |
|---|---|---|
| grabbing one frame | ~1 s | ~15 ms |
| re-indexing | 5.6 s | 0.36 s |
| building the proxy | — | about one decode of the original (ffmpeg CLI speed) |

A proxy is only made when the original is heavier: larger than the proxy
resolution, above its frame rate, or not H.264. Changing the settings
rebuilds proxies on the next index or with *Apply to all videos*. Proxies live
in the cache folder next to the index (`<cache>/<fingerprint>/proxy.mp4`) and
never replace or modify the original.

Settings → Proxy, or `pipeline.indexing.proxy`:

| Key | Default | Meaning |
|---|---|---|
| `enabled` | `true` | create proxies |
| `height` | `480` | shorter side in pixels (never upscaled) |
| `max_fps` | `30` | frame-rate cap; `0` keeps the source rate |
| `quality` | `standard` | `low`, `standard` or `high` (x264 CRF 28 / 23 / 20, or a bitrate for other encoders) |
| `audio` | `true` | include AAC audio (speech is read from the original when the proxy is silent) |
| `encoder` | `auto` | `libx264`, then the platform encoder (`h264_videotoolbox`, `h264_mf`, `h264_nvenc`, `h264_qsv`, `h264_amf`), then `mpeg4`; or name one |
| `keyframe_sec` | `1.0` | keyframe interval (seek speed) |
| `use_for_analysis` | `true` | decode the proxy for the AI stages |

Playing the proxy in the workspace is the app setting `proxy_preview`
(default `true`).

### Memory

Loaded models are kept **ready** between tasks, so the next search or analysis
starts immediately, and memory is given back in steps when they sit idle:

| State | Meaning | When |
|---|---|---|
| active | a job is using the model | while a job runs |
| ready | loaded and idle | after a job |
| light | weights loaded, large working buffers (VLM context / KV cache) freed; re-created in well under a second | `context_idle_sec` idle (default 60 s) |
| unloaded | removed from memory, loaded again by the next job | `keep_warm_sec` idle (Settings → Memory → *Keep models ready*, default 15 min) |

Loading a model that would exceed the budget (Settings → *Memory limit*,
default 60 % of RAM) first unloads idle models, largest first. After every
job, freed heap is returned to the operating system. Speech-recognition
buffers exist only while a transcript is written, and ONNX Runtime's
grow-only CPU arena is disabled. The app also frees memory when its window is
hidden (buffers and caches), on operating-system memory pressure (idle
models), and from Settings → Memory → *Free memory now*, which also shows
current usage and the state of each model.

Models are loaded only when a job needs them: re-indexing a cached video loads
no encoder, and text embeddings (the tag vocabulary, background prompts, recent
searches) are cached on disk in `cache_dir/text`, so writing a script usually
needs no text encoder at all. The two ONNX graphs of a frame encoder load
separately (indexing needs the image graph, searching the text graph) and are
released when the model goes light.

On machines with 16 GB or less (`exclusive_models`), idle models are unloaded
before another one loads, so the frame encoder, the speech model and the
vision-language model are never in memory together: on unified memory the GPU
shares RAM, and two large models push the system into swap or out of GPU memory.

The vision-language model's context is sized to each request (prompt, frames and
answer) instead of `n_ctx`, which is only the upper bound. If the GPU runs out of
memory anyway, the request is retried once with a fresh, leaner context, so one
failure does not spoil the rest of a script.

**Near-lossless mode** (`near_lossless`, automatic on 8 GB machines; Settings →
Performance → *Exact results* turns it off) saves more memory and time at the cost
of very small numerical differences: an 8-bit KV cache for the vision-language
model, flash attention for the speech model, the half-precision text encoder when
`text_encoder.fp16.onnx` is installed (see `tools/export/prepare_models.py`), and
the fixed part of each prompt placed before the frames so the model reuses it
from the previous request instead of evaluating it again.

**Parallel scene descriptions** (`pipeline.analysis.parallel_scenes`, default
`auto`): in near-lossless mode the vision-language model can describe several
segments at once as separate sequences (each sees only its own frames; the shared
instruction is evaluated once). Whether that is faster depends on the GPU, so `auto`
measures it on the first segments of a script (one at a time, then batched) and
keeps batching only when it is clearly faster per token; the log says which it chose.
Descriptions are the same apart from rare wording differences (batched arithmetic is
not bit-identical), so *Exact results* turns it off. A number caps the batch size
(`1` = always one at a time); a model's `params.parallel` forces a size without measuring.

Engine keys (`runtime.memory` in the engine config; the app writes
`keep_warm_sec`, `budget_mb` and `near_lossless` from Settings):

| Key | Default | Meaning |
|---|---|---|
| `keep_warm_sec` | `900` | unload a model after this long unused; `0` keeps it until trimmed |
| `context_idle_sec` | `60` | release working buffers after this long unused |
| `budget_mb` | `0` | loaded-model budget; `0` = 60 % of RAM, negative = unlimited |
| `index_cache_mb` | `256` | frame-embedding indexes kept in memory for fast repeat searches |
| `onnx_cpu_arena` | `false` | ONNX Runtime's CPU arena (slightly faster, never shrinks) |
| `exclusive_models` | automatic | unload idle models before loading another; automatic = on at 16 GB or less |
| `near_lossless` | automatic | near-lossless savers above; automatic = on at 8 GB or less, `false` = exact results |

`pipeline` holds overrides of `config/pipeline.defaults.json`:

| Key | Default | Meaning |
|---|---|---|
| `indexing.decoder` | `ffmpeg` | frame source backend |
| `indexing.fps` | `1.0` | frames embedded per second (re-index after changing) |
| `indexing.hwaccel` | `auto` | `auto`, `none`, `cuda`, `vaapi`, `videotoolbox`, `d3d11va` … |
| `indexing.decode_max_side` | `512` | decode resolution before model preprocessing |
| `indexing.thumbnails.*` | 120 max, ≥ 2 s apart, 90 px | timeline hover thumbnails |
| `scoring.background_prompts_file` | `prompts/background.en.json` | "anything" prompts a concept must beat |
| `scoring.background_prompts` | `[]` | inline alternative to the file |
| `scoring.calibration` | `"model"` | or `{"type":"sigmoid","slope":40,"center":0.02}` / `{"type":"softmax","temperature":0.01}` |
| `smoothing.filter` | `median` | `median`, `mean`, `none` |
| `smoothing.window_sec` | `3` | filter window |
| `smoothing.method` | `viterbi` | `viterbi`, `hysteresis`, `threshold` |
| `smoothing.threshold` | `0.5` | probability that counts as present |
| `smoothing.viterbi.switch_penalty` | `4.0` | higher = fewer, longer segments |
| `smoothing.hysteresis.enter` / `exit` | `0.6` / `0.4` | start / end thresholds |
| `segments.min_duration_sec` | `2` | drop shorter segments |
| `segments.merge_gap_sec` | `3` | merge closer segments |
| `segments.snap_to_shots` | `true` | align bounds to the nearest cut … |
| `segments.snap_tolerance_sec` | `1.5` | … within this distance |
| `verification.enabled` | `true` | default for Accurate searches |
| `verification.frames_per_segment` | `6` | frames shown to the VLM |
| `verification.max_segments` | `40` | best candidates verified per search |
| `verification.image_max_side` | `448` | frame size for the VLM |
| `verification.refine_bounds` | `true` | accept tightened start/end for "partial" answers |
| `verification.prompt_file` | `prompts/verify.en.txt` | prompt template (`{{query}}`, `{{start}}` …) |
| `analysis.vocabulary_file` | `vocabulary/tags.en.json` | concepts scanned by the frame encoder; add your own (`templates`, `categories`, `safety`) |
| `analysis.tag_threshold` | `0.6` | probability a tag must reach |
| `analysis.tag_min_duration_sec` | `1.5` | drop shorter tag segments |
| `analysis.tag_top_k` | `5` | a tag must also rank among the k best vocabulary entries of the frame |
| `analysis.describe_prompt_file` | `prompts/describe.en.txt` | scene description instruction (`{{start}}`, `{{end}}`, `{{frames}}` …) |
| `analysis.speech_language` | `auto` | default spoken language (the app's setting overrides it per request) |
| `images.prompt_file` / `images.locate_prompt_file` | `prompts/describe_image.en.txt` / `prompts/locate_objects.en.txt` | the description and object-finding questions for still images |
| `images.decode_max_side` | `1600` | working size of an image |
| `images.mask_max_side` | `1024` | long side of stored object masks |
| `images.depths.<quick\|standard\|deep>` | quick: no objects, 672 px; standard: 40 objects, 896 px; deep: 60 objects, 1120 px | `objects`, `image_max_side` (sent to the vision-language model), `max_objects` |
| `analysis.parallel_scenes` | `auto` | segments described at once: `auto` measures, a number caps it, `1` = one at a time |
| `analysis.depths.<quick\|standard\|deep>` | see defaults | `use_shots`, `max_window_sec`, `min_window_sec`, `frames` per described window |

Prompt and vocabulary files are copied to `<data>/resources/` on first start.
Edit them there to change the wording, or the concepts that are tagged,
without rebuilding.

Environment variables read by the app:

| Variable | Effect |
|---|---|
| `EMAI_DATA_DIR` | use another data folder (portable installs) |
| `EMAI_FAKE_ENGINE=true` | simulated engine, no models needed (UI work, demos) |
| `EMAI_LIBRARY_PATH` | load `libemai` from a custom path |
