# Building

Requirements on every platform:

- CMake ≥ 3.24
- a C++20 compiler (GCC 13, Clang 16, MSVC 2022)
- Python 3 (test fixtures)
- Flutter 3.47+ for the app

ONNX Runtime, llama.cpp and whisper.cpp are downloaded by CMake. FFmpeg comes from the
system (Linux/macOS), from a prebuilt package (Windows) or is built from source (iOS).

## One-click builds on a Windows PC

One Windows PC builds three of the platforms. Double-click a launcher in the repository root:

| Launcher | Builds | Output | Needs |
|---|---|---|---|
| `build-windows.cmd` | Windows app (with the C++ core) and its installer | `dist\windows\easy_mam-<version>-windows-x64-setup.exe`, the app folder and a `.zip` | Visual Studio 2022 or later (Desktop development with C++), Flutter, Inno Setup 6 or later |
| `build-android.cmd` | Android APK + App Bundle | `dist\android\easy_mam-<version>-release.apk` / `.aab` | Flutter with the Android SDK (Android Studio) |
| `build-linux.cmd` | Linux app, in a Docker container | `dist\linux\easy_mam-<version>-linux-x64\` + `.tar.gz` | Docker Desktop (Linux containers, WSL 2 backend) |
| `build-all.cmd` | all three, one after the other | `dist\` | all of the above |

Each launcher runs the PowerShell script of the same name in `scripts\` and keeps
its window open at the end. They take options too, for example
`build-android.cmd -SplitPerAbi`, `build-windows.cmd -OrtFlavor directml` or
`build-all.cmd -Targets windows,android`.

One-time setup:

1. Install Git, Flutter, Visual Studio 2022 or later with *Desktop development with C++*,
   Inno Setup 6 or later (`winget install JRSoftware.InnoSetup`), Android Studio
   (then run `flutter doctor --android-licenses`) and Docker Desktop. In Android Studio's
   SDK Manager › SDK Tools, tick *Show Package Details* and install the **NDK (Side by side)**
   version Flutter asks for (for example 28.2.13676358): Gradle's automatic NDK install can fail.
2. Turn on **Developer Mode** (Settings › System › For developers). Flutter needs it for plugin symlinks.
3. Clone to a short path such as `C:\src\easy-mam-ai`. Native dependencies unpack into deep folders;
   the script turns on git's long-path support for its own downloads. If a build still fails with
   *path too long*, turn on Windows long paths once (administrator PowerShell, then reboot):
   `New-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force`.
4. Run `flutter doctor` and fix what it reports for Windows and Android.

`build-windows.cmd` downloads a BtbN LGPL *shared* FFmpeg into `.deps\ffmpeg` the
first time, or uses `-FFmpegRoot` or `FFMPEG_ROOT`. The C++ core builds in `.deps\core-build`
(set `EMAI_CORE_BINARY_DIR` to change it), which keeps its deepest files under MSBuild's
260-character path limit. It copies the Visual C++ runtime
DLLs next to `easy_mam.exe`, so the zip runs on PCs without the redistributable.

**Windows installer.** `build-windows.cmd` ends by compiling
[`app/windows/installer/easy_mam.iss`](../app/windows/installer/easy_mam.iss) with Inno Setup
into `easy_mam-<version>-windows-x64-setup.exe`. Without Inno Setup it skips this step and says
so (`-NoInstaller` skips it on purpose). The installer:

- installs for the current user without admin rights, or for all users when chosen on its first page;
- adds a Start menu entry, an optional desktop icon, and *Easy MAM* in Settings › Apps;
- registers `easymam://`, where the browser returns a cloud sign-in (the app also registers it
  for the current user each time it starts, so an unzipped copy signs in too);
- upgrades in place when a newer version is installed, and offers to close a running Easy MAM first;
- on uninstall, removes the program and the Easy MAM folder with its File Explorer sidebar entry
  and the `easymam://` registration (`easy_mam.exe --uninstall-cleanup`), as signing out does. The library, models and settings stay.

The installer is not code-signed, so Windows SmartScreen warns on first run (*More info › Run anyway*).
Signing it needs a code-signing certificate and `signtool`.

**Docker.** Only Linux builds in Docker. A Windows app needs MSVC and the Windows SDK,
which run only on Windows, so it is built on the PC itself. Docker's Windows containers
also need a Windows host, and Flutter does not cross-compile to Windows. The Linux
container (`tools/docker/linux`) is Ubuntu 24.04 with a pinned Flutter. It copies the
checkout into a Docker volume, so its build caches never mix with the Windows build.
The first run builds the image and takes about 10 minutes. On macOS the same build
runs with `scripts/build_linux_docker.sh` (add `ARCH=arm64` for a native Apple Silicon build).
The bundle uses the distribution's FFmpeg, libmpv and GTK 3, so it targets Ubuntu 24.04
and distributions with the same library versions.

**Android signing.** Release builds use the debug key unless `app/android/key.properties`
exists (it is ignored by git):

```properties
# storeFile is relative to app/android
storeFile=upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Create the keystore with `keytool -genkey -v -keystore app/android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`.
The engine is not built for Android yet, so the Android app has the cloud features only.

**Networks that block Google's download servers.** Gradle then cannot fetch the Android
build tools, and Flutter cannot fetch its engine files (HTTP 403 or 404 from
`dl.google.com` or `storage.googleapis.com`). Use a VPN, or set mirrors once (for example
with `setx`, then open a new window). The build scripts and the Linux container use them:

| Variable | Used by | Example |
|---|---|---|
| `EMAI_GOOGLE_MAVEN_MIRROR` | Gradle (Android), tried before Google's Maven | `https://maven.aliyun.com/repository/google` |
| `FLUTTER_STORAGE_BASE_URL` | Flutter engine downloads | `https://storage.flutter-io.cn` |
| `PUB_HOSTED_URL` | Dart packages | `https://pub.flutter-io.cn` |

Mirrors serve unsigned copies of these files. Use only mirrors you trust.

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
scripts/build_core.sh macos     # LGPL FFmpeg + core; copies the dylibs into packages/emai_engine/macos/Libraries
cd app && flutter build macos
```

Requires macOS 14 or later on Apple Silicon (ONNX Runtime no longer ships Intel macOS packages). llama.cpp uses Metal automatically.

`build_core.sh macos` builds FFmpeg from source with `scripts/ios/build_ffmpeg.sh` (the same pinned,
LGPL-only configuration as iOS: VideoToolbox decoding and H.264 encoding, AAC) and links it statically
into `libemai.dylib`, so the app runs on Macs without Homebrew and ships no GPL code. Homebrew's FFmpeg
is GPL; `EMAI_SYSTEM_FFMPEG=1` uses it anyway for local development (delete `core/build/CMakeCache.txt`
when switching). Software AV1 decoding (dav1d) is not included; Macs with an M3 or later decode AV1 in
hardware. For distribution, sign the app with a Developer ID certificate and notarize it.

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
