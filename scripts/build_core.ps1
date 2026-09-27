# Build and test the C++ core on Windows (Visual Studio 2022 + CMake).
# FFmpeg: download a "shared" build (e.g. BtbN) and pass its folder:
#   .\scripts\build_core.ps1 -FFmpegRoot C:\ffmpeg -OrtFlavor directml
param(
  [string]$FFmpegRoot = $env:FFMPEG_ROOT,
  [ValidateSet("cpu", "cuda", "directml")][string]$OrtFlavor = "cpu",
  [string]$ExtraArgs = ""
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$build = Join-Path $root "core\build"
$cmakeArgs = @("-S", (Join-Path $root "core"), "-B", $build, "-DEMAI_ORT_FLAVOR=$OrtFlavor")
if ($FFmpegRoot) { $cmakeArgs += "-DFFMPEG_ROOT=$FFmpegRoot" }
if ($ExtraArgs) { $cmakeArgs += $ExtraArgs.Split(" ") }
cmake @cmakeArgs
cmake --build $build --config Release --parallel
ctest --test-dir $build -C Release --output-on-failure
