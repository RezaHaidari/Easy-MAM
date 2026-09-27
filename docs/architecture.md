# Architecture

Easy MAM AI finds *when* something happens in a video: the user types free text
("a person riding a bicycle") and gets time ranges, fully offline. The design
follows the research document [`architecture.fa.md`](architecture.fa.md): a
three-stage **cascade**. Cheap models look at every frame, and the expensive
vision-language model (VLM) only looks at a few candidates.

```
                ┌──────────────────── index once per video ────────────────────┐
 video ──► FFmpeg decode (1 pass) ─┬─► frame encoder (ONNX) ─► embeddings.f16   │
                                   ├─► shot detector ─────────► cut times      │
                                   └─► thumbnails (JPEG)                       │
                └──────────────────────────────────────────────────────────────┘
                ┌──────────────────── every search (≈ instant) ─────────────────┐
 query ──► text encoder ─► cosine vs. frames & background prompts ─► p(t)       │
       ──► smoothing (median) ─► Viterbi / hysteresis ─► segments              │
       ──► merge gaps ─► snap to cuts ─► drop short                            │
       ──► [Accurate] VLM verifies top-N segments (llama.cpp, JSON grammar)    │
                └──────────────────────────────────────────────────────────────┘
```

## Repository layout

| Path | What it is |
|---|---|
| `core/` | C++20 engine, built as `libemai` (C ABI) plus `emai_cli` |
| `packages/emai_engine/` | Flutter FFI plugin: builds and bundles the core, Dart API |
| `app/` | Flutter desktop app (Windows, macOS, Linux) |
| `config/` | model catalog, pipeline defaults, prompts (bundled into the app) |
| `tools/export/` | Python scripts that turn upstream checkpoints into model folders |
| `tools/testdata/` | synthetic fixtures (fake CLIP/TransNet ONNX, test video) |
| `scripts/` | bootstrap and build scripts |

## Core (C++)

Every third-party library sits behind an interface. `BackendRegistry` maps the
string ids used in configuration to factories. **Switching a model or library
is a config change. Adding one is a class plus one line in
`core/src/registry/builtin_backends.cpp`.**

| Interface | Role | Implementations |
|---|---|---|
| `IFrameSource` | decode frames; one pass feeds several consumers at different fps/sizes | `ffmpeg` (HW decode: CUDA, VAAPI, VideoToolbox, D3D11VA) |
| `IShotDetector` | streaming cut detection | `histogram` (built-in), `transnetv2_onnx` |
| `IEmbeddingModel` | L2-normalized image and text embeddings | `onnx_clip`, driven entirely by `model.json` |
| `ITokenizer` | text → ids | `clip_bpe` (own implementation, parity-tested against open_clip), `sentencepiece` |
| `IVerifier` | confirm / reject / tighten a candidate segment | `llama_mtmd` (llama.cpp + libmtmd), `none` |
| `ISceneDescriber` | structured description of a segment (via `IVerifier::describer()`) | `llama_mtmd` (the same loaded model) |
| `ITranscriber` | speech → time-coded text | `whisper_cpp` (whisper.cpp, sharing llama.cpp's ggml), `none` |

Other modules:

- `config/`: typed, validated configuration. Unknown keys produce warnings, and the defaults are unit-tested against `config/pipeline.defaults.json`.
- `scoring/`: concept vector and calibration (sigmoid over the margin against background prompts, or softmax).
- `temporal/`: pure functions for median/mean filters, 2-state HMM Viterbi, hysteresis, and segment operations.
- `index/`: the on-disk cache per video fingerprint (FNV-1a of size plus the head and tail MB). Several encoders can coexist per video.
- `pipeline/`: `IndexJob`, `QueryJob`, `AnalyzeJob` and `SearchJob`, which emit JSON events.
- `analysis/`: the video script. `annotations` (the `analysis.json` document and search tokenization with light stemming), `vocabulary` (tag concepts), `analysis_windows` (shot- or chunk-based windows per depth) and `bm25`.
- `describe/`, `transcribe/`: scene description contract (fields, GBNF grammar, prompt) and the speech interface.

### Video script and search

`AnalyzeJob` needs an index and runs three independent stages:

1. **tags**: every vocabulary concept (prompt ensemble) is scored against the
   cached frame embeddings with the same calibration and temporal smoothing as
   search. A concept must also rank among the top-k concepts of each frame,
   which suppresses generic matches.
2. **speech**: FFmpeg decodes the audio track to 16 kHz mono and the
   transcriber returns time-coded utterances.
3. **scenes**: windows follow shot cuts (split when longer than the depth's
   limit, merged when very short). A few frames of each window go to the VLM,
   which fills a fixed JSON schema. Safety labels come from a closed set.

`SearchJob` builds one BM25 corpus over every annotation of the searched
videos. Relevance combines BM25 with query-term coverage and an exact-phrase
boost, and is weighted by the annotation's confidence. Visual segments come
from the embedding cascade. Evidence for the same moment (≥ 50 % overlap) is
fused with a noisy-or (visual weighted 0.8), so a moment that is both described
and visually matched ranks first.
- `engine/`: `Engine`, the thread-safe facade. It owns config snapshots, lazily loaded models and two job lanes: index and analysis on one, query and search on the other, so long indexing never blocks search.
- `api/`: the C ABI (`include/emai/emai.h`), documented in [`c-api.md`](c-api.md).

### Memory

`Engine` owns one slot per model role. Jobs receive a lease (a `shared_ptr`
whose release stamps the slot's last use), so a model is never unloaded while
a job holds it. A janitor thread moves idle models from ready to light
(`IVerifier::release_buffers()` frees the llama context) to unloaded, and a
budget check evicts idle models before a large one loads. Freed heap is
returned to the OS after jobs (`malloc_trim`, zone pressure relief,
`_heapmin`). `DataCache` keeps recently used embedding indexes (bounded in
bytes) and parsed scripts (bounded in count), keyed by file path, modification
time and size, so re-indexing invalidates them automatically.

### Why these choices

- **Embeddings are computed once.** A new search only needs one text embedding and a matrix product, so follow-up searches finish in milliseconds.
- **Timestamps come from frame scores, not from the VLM.** This follows REZE (2026) and the doc's findings. The VLM only sees 4–8 frames of a short window, where grounding is reliable. It answers through a GBNF grammar, so its output is always parseable JSON.
- **The C ABI takes and returns JSON.** The ABI has 15 functions and stays stable while the payload schemas evolve. Event strings are owned by the receiver, which is what Dart's asynchronous `NativeCallable.listener` needs.
- **Exceptions stay inside the core.** Each job ends with exactly one terminal event: `done`, `error` or `cancelled`.

### Threading

- `emai_index_video` and `emai_query` enqueue a job on a lane and return at once. Events are delivered from the lane thread.
- While indexing, decoding runs on the lane thread and embedding runs on a worker fed by a bounded queue (backpressure), so decode and inference overlap.
- ONNX Runtime sessions are shared between jobs (`Run` is thread-safe). The llama.cpp verifier serializes its calls with a mutex.
- Cancellation is cooperative (`CancelToken`). It is checked per decoded frame, per batch and per generated token.

## Flutter layers

```
presentation   features/*  (pages, widgets, Riverpod Notifiers)
      │
domain         entities + interfaces: AnalysisEngine, MediaPlayer, *Repository
      │
data           NativeAnalysisEngine (emai_engine FFI) | FakeAnalysisEngine
               File*/Catalog* repositories, ModelDownloader, exporters, MediaKitPlayer
```

- Riverpod providers are the dependency-injection container (`app/providers.dart`). Tests and demos swap implementations with overrides: fake engine, in-memory repositories, fake player.
- The value types in `package:emai_engine` (`VideoInfo`, `SegmentResult`, events) are plain Dart. They act as the shared kernel between the domain and the FFI layer.
- `EngineConfigBuilder` turns settings plus installed models into the engine's JSON config. `engineSyncProvider` pushes every change to the running engine with `emai_engine_reconfigure`.
- User data lives in one folder: `settings.json`, `library.json`, `labels/`, `posters/`, `models/`, `cache/`. All files are written atomically.

## Performance (estimates from the design doc)

| | 10-minute video, 1 fps |
|---|---|
| Decode + embed (SigLIP2-B, GPU) | ~10–30 s once |
| Search (Fast) | < 1 s |
| Verify 20–40 segments (Qwen3-VL-4B Q4, 8 GB GPU) | ~30–90 s |

These are the doc's engineering estimates, not benchmarks. Measure on your own
data with `emai_cli eval` (see [`models.md`](models.md#evaluating)).
