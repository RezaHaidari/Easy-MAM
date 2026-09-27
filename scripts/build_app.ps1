# Build the Windows desktop app. The core is compiled by the emai_engine plugin;
# core options are passed through EMAI_CORE_CMAKE_ARGS.
#   .\scripts\build_app.ps1 -FFmpegRoot C:\ffmpeg
param([string]$FFmpegRoot = $env:FFMPEG_ROOT, [string]$Mode = "release")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Remove-Item -Recurse -Force (Join-Path $root "app\assets\config") -ErrorAction SilentlyContinue
Copy-Item -Recurse (Join-Path $root "config") (Join-Path $root "app\assets\config")
if ($FFmpegRoot) { $env:EMAI_CORE_CMAKE_ARGS = "-DFFMPEG_ROOT=$FFmpegRoot $env:EMAI_CORE_CMAKE_ARGS" }
Push-Location (Join-Path $root "app")
flutter pub get
flutter build windows "--$Mode"
Pop-Location
