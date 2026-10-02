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
# pub.dev can refuse some networks (HTTP 403): fall back to the local package cache.
flutter pub get
if ($LASTEXITCODE -ne 0) { Write-Host "pub.dev unreachable: using the local package cache"; flutter pub get --offline }
flutter build windows --no-pub "--$Mode"
Pop-Location
