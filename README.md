# Easy MAM AI

Offline **temporal tagging for video**. Easy MAM AI writes a time-coded
script of each video: what happens in every segment, who is speaking and what
they say, which animals, objects and on-screen text appear, which teams play
and the score, and content-safety flags. Search that script across your whole
library, or type any other description ("a person riding a bicycle", "a red
car at night") to find the time ranges where it happens. Everything runs on
your computer, iPhone or iPad: no upload, no cloud.

![Workspace](docs/images/workspace.png)

| Library | Models | Dark mode |
|---|---|---|
| ![Library](docs/images/library.png) | ![Models](docs/images/models.png) | ![Dark](docs/images/workspace-dark.png) |

## How it works

The app follows the three-stage cascade from the design document ([`docs/architecture.fa.md`](docs/architecture.fa.md)):

1. **Embed.** A fast open-vocabulary encoder (SigLIP 2, Perception Encoder, MobileCLIP 2) embeds 1–2 frames per second, once per video.
2. **Segment.** Each search turns text similarity into per-frame probabilities. Median smoothing and a 2-state HMM (Viterbi) or hysteresis then produce segments, which are merged and snapped to shot cuts.
3. **Verify.** In Accurate mode a small vision-language model (Qwen3-VL 2B/4B through llama.cpp) checks only the best candidates, tightens their bounds and writes a caption.

Follow-up searches reuse the cached embeddings and take well under a second.

**The video script** ("describe everything") is written once per video, right after indexing:

| Stage | Model | Produces |
|---|---|---|
| Tags | frame encoder, over the cached embeddings | ~300 activities, sports, animals, vehicles, objects, scenes and content-safety concepts ([`config/vocabulary/tags.en.json`](config/vocabulary/tags.en.json)) |
| Speech | Whisper through whisper.cpp | time-coded transcript in ~100 languages |
| Scenes | the vision-language model | per shot (or window): summary, setting, actions, people and their appearance, animals, objects, on-screen text, sport, teams, score, safety flags, tags; JSON is enforced by a grammar |

The depth is chosen per video: **Quick** (one description every ~10 s),
**Standard** (one per shot) or **Deep** (≤ 6 s windows, five frames each).

**Library search** ranks moments from every video together. BM25 over the
script (stemmed, with coverage and exact-phrase boosts) is fused with visual
similarity from the frame embeddings, so both described and undescribed
moments are found, and overlapping evidence is merged into one result. The app
keeps the scripts' words in a full-text index (SQLite FTS5) next to the library,
so text matches appear in milliseconds while you type, also in libraries of
millions of files and while files are being analysed; the engine adds the visual
matches from embeddings it keeps in memory.

## Features

- **First start.** The app downloads the best models for the device by itself (by memory class), with progress and the time left; no setup, no model names.
- **Library.** Drag and drop or import photos, videos and folders. Files are used where they are; only thumbnails and analysis are stored by the app. Posters, background indexing and script writing with progress; analysis depth per item. Browse everything at once or by real folders (Photos albums, watched folders, the folders files are in).
- **Watching.** Off by default: watch folders, the iPhone's Photos library or every photo and video on a Mac. New files are added and analysed, deleted ones leave the library, also while the app is in the background (menu bar on macOS, background tasks on iOS).
- **Activity.** A time-lapse per file: what was done to it and how long each step took.
- **Images.** Add single photos, many at once, or whole folders (drag and drop works too). Each image gets a full description, keywords and every notable object located and cut out with its exact outline (Qwen3-VL + SAM 2.1): selecting a keyword or an object lights it up on the image with the rest dimmed. Images appear in library search next to videos.
- **Proxies.** A 480p MP4 copy of heavy videos (4K, high frame rate, HEVC/ProRes …) is made once while indexing. Previews play it, and every AI stage decodes it, so 4K footage is processed at 480p speed. Resolution, frame rate, quality, audio and encoder are configurable, and the proxy can be switched off.
- **Search.** One box for the whole library: scenes, speech, tags, safety flags and visual matches, with filters; results update as you type, and a result opens the video at that moment.
- **Easy MAM Cloud.** Sign in (or create an account) in the system's secure sign-in sheet; browse the project's folders and files, preview them (video streams, nothing downloaded), upload from the library or the disk with progress, speed and the server's checks, download (to the library too), and see which files are in the cloud by their badge. The account, plan and storage are in Settings. See [docs/cloud.md](docs/cloud.md).
- **Right-click everywhere.** Library cards and folders, search results, activity, the video and image pages, script lines and keywords: open, open with the default app, show in Finder, copy, upload to the cloud.
- **Script and Keywords.** Each video's segment-by-segment script (descriptions, transcript, tags, safety badges) and every extracted keyword grouped by type (objects, people, actions, teams, on-screen text …). Export the script as Markdown, SRT or JSON.
- **Workspace.**
  - Player with a multi-lane timeline: shot cuts, confidence curve, script lanes (scenes, speech, safety), hover thumbnails, zoom and pan.
  - Progressive results: hatched = candidate, solid = verified.
  - Fast / Accurate modes, 👍/👎 feedback, and alternative phrasings with `|` ("cycling | riding a bike").
  - Export to JSON, CSV or WebVTT chapters.
  - Keyboard shortcuts: Space, ←/→, J/K, `/`.
- **Developer options** (type "ems developer" into the settings search): the Models page, engine logs and advanced settings, hidden by default.
- **Models.**
  - One model per role, swappable at any time.
  - In-app download (resume and SHA-256), add from folder, and a golden-vector validation that proves the C++ runtime matches the Python reference.
- **Settings.**
  - Compute device (CPU, CUDA, DirectML, Core ML, OpenVINO), threads, verifier on the GPU.
  - Segmentation tuning; everything else is in a human-editable `settings.json`.
- **Configurable everything.**
  - Models are self-describing folders (`model.json`).
  - Third-party libraries are pinned and switchable in one CMake file.
  - Backends are chosen by name through a registry, so adding one takes one class and one line.

## Quick start

```sh
scripts/bootstrap.sh          # Linux/macOS prerequisites (Windows: see docs/building.md)
scripts/build_core.sh         # C++ core + tests
scripts/build_app.sh          # desktop app
scripts/build_ios.sh          # iOS engine (then: cd app && flutter run -d <iPhone>)
build-all.cmd                 # Windows PC: Windows, Android and Linux (Docker) in one click
```

Then open **Models** and download *SigLIP 2* (frame encoder), *Qwen3-VL*
(scene descriptions and verification) and *Whisper* (speech). Import videos;
their scripts are written in the background. Search from the **Search** page or
inside a video.

To work on the UI without any models:

```sh
cd app && EMAI_FAKE_ENGINE=true flutter run -d linux
```

## Repository

| Path | |
|---|---|
| [`core/`](core) | C++20 engine: FFmpeg, ONNX Runtime, llama.cpp (mtmd), whisper.cpp, C ABI, `emai_cli` |
| [`packages/emai_engine/`](packages/emai_engine) | Flutter FFI plugin: builds and bundles the core, typed Dart API |
| [`app/`](app) | Flutter app: Windows, macOS, Linux, iPhone and iPad ([iOS notes](docs/ios.md)) |
| [`config/`](config) | model catalog, pipeline defaults, prompts, tag vocabulary |
| [`tools/export/`](tools/export) | export SigLIP 2 / PE / MobileCLIP 2 / TransNetV2 to model folders |
| [`docs/`](docs) | [architecture](docs/architecture.md) · [configuration](docs/configuration.md) · [models](docs/models.md) · [extending](docs/extending.md) · [building](docs/building.md) · [C API](docs/c-api.md) |

## Status of this MVP

What is tested:

- Core unit tests and end-to-end integration tests run on synthetic fixtures: FFmpeg video and audio decode, ONNX Runtime, both tokenizers, Viterbi segmentation, shot detection, caching, the verification flow, the vocabulary tag scan, script writing and library search (with scripted vision-language and speech backends), cancellation and the C ABI.
- The Dart FFI layer is tested against the real library.
- The app has unit and widget tests.
- The CLIP tokenizer matches open_clip on the real vocabulary.
- The Linux app was built and driven end to end with a test encoder.

What was not run in the development environment (Hugging Face was not
reachable from it):

- real SigLIP 2, PE, Qwen3-VL or Whisper weights (so the quality of descriptions, transcripts and tags on real footage is not measured here);
- the export scripts;
- the catalog download URLs;
- the Windows and macOS builds, which CI covers.

Validate each real model with `emai_cli validate-model` and measure accuracy
with `emai_cli eval` on your own annotated videos.

Out of scope for the MVP, and prepared for by the interfaces:

- mobile backends (MediaCodec, LiteRT-LM / Gemma 4);
- YOLOE object prompts (AGPL);
- speaker diarization and face identity (who is speaking, by name);
- non-speech audio events (applause, whistle, music);
- a text-embedding index for semantic (synonym-aware) script search.

Model licences differ. See the table in [`docs/models.md`](docs/models.md). This
repository does not yet declare a licence for its own code.
