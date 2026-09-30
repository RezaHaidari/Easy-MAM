# Building

Requirements on every platform:

- CMake ≥ 3.24
- a C++20 compiler (GCC 13, Clang 16, MSVC 2022)
- Python 3 (test fixtures)
- Flutter 3.47+ for the app

ONNX Runtime, llama.cpp and whisper.cpp are downloaded by CMake. FFmpeg comes from the
system (Linux/macOS), from a prebuilt package (Windows) or is built from source (iOS).

## Linux

```sh
scripts/bootstrap.sh            # apt: build tools, FFmpeg dev (incl. libswresample), GTK, libmpv
scripts/build_core.sh           # core + unit/integration tests
scripts/build_app.sh            # app/build/linux/x64/release/bundle/easy_mam
```

The bundle contains `libemai.so` and ONNX Runtime. FFmpeg and libmpv are
system libraries (distribution packages, Flatpak or AppImage).

## macOS

```sh
scripts/bootstrap.sh            # Homebrew: cmake, ninja, ffmpeg
scripts/build_core.sh macos     # also copies the dylibs into packages/emai_engine/macos/Libraries
cd app && flutter build macos
```

Requires macOS 14 or later on Apple Silicon (ONNX Runtime no longer ships Intel macOS packages). llama.cpp uses Metal automatically. For distribution, relocate Homebrew's
FFmpeg dylibs into the app bundle (for example with `dylibbundler`) and sign
them.

## iOS (iPhone and iPad)

Requires Xcode 26 and an iOS 26 simulator runtime or device. See [ios.md](ios.md) for how the app
behaves on phones and tablets.

```sh
scripts/build_ios.sh            # FFmpeg (static, LGPL) + core for device and Apple Silicon simulator
                                # -> packages/emai_engine/ios/Frameworks/emai.xcframework
scripts/build_ios.sh test       # also runs the core tests in a booted iOS simulator
cd app && flutter run -d <device>              # or: flutter build ios --release
```

- **FFmpeg** is built from source by `scripts/ios/build_ffmpeg.sh` (pinned version; LGPL; VideoToolbox
  and AudioToolbox; all demuxers and decoders; only the H.264 VideoToolbox and AAC encoders).
- **ONNX Runtime** is Microsoft's static iOS package (`pod-archive-onnxruntime-c`, with the Core ML
  execution provider). Its usage telemetry is switched off by the engine.
- llama.cpp and whisper.cpp use **Metal**, with the shaders built into the library.
- Everything is linked into one dynamic framework, `emai.framework`. The plugin's podspec vendors it.
- Dependency sources already fetched by a desktop build (`core/build/_deps`) are reused.
- The simulator runs the models on the CPU (its Metal and Core ML are limited), so it is slow but
  exercises the whole pipeline.

**Signing.** Set your team in Xcode (Runner › Signing) or in `app/ios/Flutter/Team.xcconfig`.
`EMAI_TEAM_TIER` in the same file chooses the entitlements:

| Tier | Entitlements | Effect |
|---|---|---|
| `free` (personal Apple ID) | none | Standard per-app memory limit; analysis pauses in the background unless the system grants the GPU. Apps signed this way expire after 7 days. |
| `paid` (Apple Developer Program) | increased memory limit, extended virtual addressing, continued-processing GPU | The 4B vision model fits 8 GB devices; analysis keeps using the GPU in the background. Enable the same capabilities for the App ID. |

## Windows

1. Install Visual Studio 2022 (Desktop C++), CMake, Python and Flutter.
2. Download an FFmpeg **shared** build, for example BtbN `ffmpeg-n7.1-latest-win64-lgpl-shared-7.1.zip`, and extract it (say to `C:\ffmpeg`).
3. Build:

   ```powershell
   .\scripts\build_core.ps1 -FFmpegRoot C:\ffmpeg              # optional: -OrtFlavor directml|cuda
   .\scripts\build_app.ps1 -FFmpegRoot C:\ffmpeg
   ```

The plugin copies `emai.dll`, `onnxruntime.dll` and the FFmpeg DLLs next to
`easy_mam.exe`.

## GPU builds

| Target | Core options |
|---|---|
| NVIDIA (Linux/Windows) | `-DEMAI_ORT_FLAVOR=cuda -DGGML_CUDA=ON` (CUDA 12 toolkit) |
| Windows, any GPU | `-DEMAI_ORT_FLAVOR=directml -DGGML_VULKAN=ON` (Vulkan SDK) |
| Apple Silicon | default (Core ML EP via `onnx_providers: ["coreml"]`, Metal for llama.cpp) |

Pass them to the app build with `EMAI_CORE_CMAKE_ARGS`. At runtime the
provider list falls back to the CPU when a GPU provider fails to load.

On macOS, CoreML compiles each model the first time it is loaded (about 10 s
for a SigLIP 2 encoder). Compiled models are kept in `<cache>/providers/`,
so later starts skip this; copies compiled from an older version of a model
file are deleted automatically. When CoreML's ML Program format rejects a model,
its NeuralNetwork format is tried before the CPU, and the failure is recorded
so the next start goes straight to the provider that works.

With `onnx_providers: ["auto"]` (the default), the first load of each model file
times every available provider on a representative batch and keeps the fastest;
later loads use that choice directly. An accelerator is not always faster: the
onnx-community SigLIP 2 exports are split by CoreML into about 80 pieces, and on
an M2 the CPU runs them 1.8× (images) to 4× (text) faster. Clearing the cache in
Settings forgets the measurements and recorded failures.

Hardware video decoding (VideoToolbox, CUDA, VAAPI, D3D11VA) falls back to
software decoding for the rest of a job if the hardware decoder fails
mid-stream. Decoded frames are copied from the GPU only when they are used.

## Tests

```sh
ctest --test-dir core/build --output-on-failure                  # C++ unit + end-to-end
(cd packages/emai_engine && EMAI_LIBRARY_PATH=../../core/build/libemai.so \
   EMAI_FIXTURES=../../core/build/fixtures flutter test)           # FFI layer against the real library
(cd app && flutter analyze && flutter test)                        # app unit + widget tests
python tools/export/test_clip_tokenizer_parity.py --emai-cli core/build/emai_cli --open-clip-dir <open_clip>
```

The integration tests run the real pipeline (FFmpeg → ONNX Runtime → scoring →
Viterbi → segments → verification) on synthetic fixtures generated by
`tools/testdata/make_fixtures.py`. The fixtures are a colour-bar video and tiny
ONNX models with the same interfaces as the real ones, so no downloads are
needed.

## Command-line tool

```sh
emai_cli probe video.mp4
emai_cli index  --encoder ~/models/siglip2 video.mp4
emai_cli query  --encoder ~/models/siglip2 --verifier ~/models/qwen3-vl-4b video.mp4 "a red car"
emai_cli analyze --encoder ~/models/siglip2 --verifier ~/models/qwen3-vl-4b \
                 --transcriber ~/models/whisper-small --depth deep video.mp4
emai_cli search --encoder ~/models/siglip2 "horse running" video1.mp4 video2.mp4
emai_cli eval   --config engine.json annotations.json
emai_cli validate-model ~/models/siglip2
emai_cli tokenize ~/models/siglip2 "a red car"
emai_cli backends
```
