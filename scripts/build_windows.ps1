# Build the Windows desktop app (with the C++ core) into dist\windows: a folder, a .zip and,
# when Inno Setup (6 or later) is installed, an installer (...-setup.exe).
#   .\scripts\build_windows.ps1                         FFmpeg is downloaded into .deps\ffmpeg
#   .\scripts\build_windows.ps1 -FFmpegRoot C:\ffmpeg   use an FFmpeg "shared" build you already have
#   .\scripts\build_windows.ps1 -OrtFlavor directml     ONNX Runtime with DirectML (any GPU)
#   .\scripts\build_windows.ps1 -NoInstaller            folder and .zip only
# Needs Visual Studio 2022 with "Desktop development with C++", and Flutter.
param(
  [string]$FFmpegRoot = $env:FFMPEG_ROOT,
  [ValidateSet("cpu", "directml", "cuda")][string]$OrtFlavor = "cpu",
  [ValidateSet("release", "debug", "profile")][string]$Mode = "release",
  [switch]$NoInstaller
)
. (Join-Path $PSScriptRoot "build_common.ps1")

function Get-VisualStudioPath {
  $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
  if (-not (Test-Path $vswhere)) { return $null }
  $path = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  if ($path) { return ($path | Select-Object -First 1) }
  return $null
}

# Downloads BtbN's LGPL shared FFmpeg (7.1, or the newest release branch) into .deps\ffmpeg.
function Get-FFmpeg {
  $dest = Join-Path $RepoRoot ".deps\ffmpeg"
  if (Test-Path (Join-Path $dest "lib\avformat.lib")) { return $dest }

  Write-Step "Downloading FFmpeg (LGPL, shared)"
  $release = Invoke-RestMethod "https://api.github.com/repos/BtbN/FFmpeg-Builds/releases/tags/latest" -Headers @{ "User-Agent" = "easy-mam-build" }
  $assets = @($release.assets | Where-Object { $_.name -match '^ffmpeg-n\d+\.\d+-latest-win64-lgpl-shared-[\d.]+\.zip$' })
  $asset = $assets | Where-Object { $_.name -like "ffmpeg-n7.1-*" } | Select-Object -First 1
  if (-not $asset) {
    $asset = $assets | Sort-Object { [version]($_.name -replace '^ffmpeg-n(\d+\.\d+).*$', '$1') } -Descending | Select-Object -First 1
  }
  if (-not $asset) { throw "No Windows FFmpeg build found at github.com/BtbN/FFmpeg-Builds. Download one by hand and pass -FFmpegRoot." }
  Write-Host "    $($asset.name)"

  $deps = Join-Path $RepoRoot ".deps"
  $zip = Join-Path $deps $asset.name
  $unpack = Join-Path $deps "ffmpeg-unpack"
  New-Item -ItemType Directory -Force -Path $deps | Out-Null
  Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
  New-CleanDirectory $unpack
  Expand-Archive $zip -DestinationPath $unpack -Force
  $inner = Get-ChildItem $unpack -Directory | Select-Object -First 1
  Remove-Item -Recurse -Force $dest -ErrorAction SilentlyContinue
  Move-Item $inner.FullName $dest
  Remove-Item -Recurse -Force $unpack, $zip
  return $dest
}

# App-local copy of the Visual C++ runtime, so the app starts on PCs without the redistributable.
function Copy-VCRuntime([string]$VsPath, [string]$Target) {
  $crt = Get-ChildItem (Join-Path $VsPath "VC\Redist\MSVC") -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^\d' } |
    Sort-Object Name -Descending |
    ForEach-Object { Get-ChildItem (Join-Path $_.FullName "x64") -Directory -Filter "Microsoft.VC1*.CRT" -ErrorAction SilentlyContinue } |
    Select-Object -First 1
  if (-not $crt) { Write-Note "Visual C++ runtime not found; target PCs need the VC++ redistributable."; return }
  Copy-Item (Join-Path $crt.FullName "*.dll") $Target -Force
}

# Inno Setup's compiler: on PATH, or the newest "Inno Setup <version>" where its installer
# (or winget) puts it.
function Get-InnoSetupCompiler {
  $cmd = Get-Command "iscc" -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  # ProgramW6432 is the 64-bit Program Files also in a 32-bit PowerShell, where ProgramFiles is (x86).
  $dirs = @($env:ProgramW6432, ${env:ProgramFiles(x86)}, $env:ProgramFiles, (Join-Path $env:LOCALAPPDATA "Programs"))
  $found = foreach ($dir in ($dirs | Select-Object -Unique)) {
    if ($dir -and (Test-Path $dir)) {
      Get-ChildItem $dir -Directory -Filter "Inno Setup *" -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName "ISCC.exe") }
    }
  }
  $newest = $found | Sort-Object { [int]($_.Name -replace '\D', '') } -Descending | Select-Object -First 1
  if ($newest) { return (Join-Path $newest.FullName "ISCC.exe") }
  return $null
}

# Flutter reports a failed install step (copying the DLLs and assets next to easy_mam.exe)
# only as "exited with code 1": run that step again so its real error is shown.
function Show-InstallError([string]$VsPath, [string]$Config) {
  $cmake = Join-Path $VsPath "Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
  $dir = Get-ChildItem (Join-Path $AppDir "build\windows") -Directory -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName "cmake_install.cmake") } | Select-Object -First 1
  if (-not $dir -or -not (Test-Path $cmake)) { return }
  Write-Step "Running the install step again to show its error"
  Push-Location $dir.FullName
  try { & $cmake "-DBUILD_TYPE=$Config" -P cmake_install.cmake } catch { Write-Host $_ } finally { Pop-Location }
}

Assert-Flutter
$vs = Get-VisualStudioPath
if (-not $vs) { throw "Visual Studio 2022 or later with 'Desktop development with C++' was not found. Install it from https://visualstudio.microsoft.com/downloads/." }
Test-SymlinkSupport
Test-LongPaths
Enable-GitLongPaths

if (-not $FFmpegRoot) { $FFmpegRoot = Get-FFmpeg }
if (-not (Test-Path (Join-Path $FFmpegRoot "include\libavformat\avformat.h"))) {
  throw "$FFmpegRoot is not an FFmpeg dev package (include\, lib\, bin\). Use a 'shared' build."
}
$ffmpeg = (Resolve-Path $FFmpegRoot).Path -replace '\\', '/'
$env:EMAI_CORE_CMAKE_ARGS = "`"-DFFMPEG_ROOT=$ffmpeg`" -DEMAI_ORT_FLAVOR=$OrtFlavor $env:EMAI_CORE_CMAKE_ARGS"
# Build the C++ core outside app\build\windows\...\plugins, whose depth pushes some
# dependency files past MSBuild's 260-character limit.
if (-not $env:EMAI_CORE_BINARY_DIR) { $env:EMAI_CORE_BINARY_DIR = Join-Path $RepoRoot ".deps\core-build" }
Write-Host "    C++ core build folder: $env:EMAI_CORE_BINARY_DIR"

Sync-Config
Invoke-PubGet

$config = (Get-Culture).TextInfo.ToTitleCase($Mode)
Push-Location $AppDir
try {
  Write-Step "Building the $Mode Windows app (the C++ core takes a while the first time)"
  & flutter build windows --no-pub "--$Mode"
  $code = $LASTEXITCODE
  if ($code -ne 0) {
    Show-InstallError $vs $config
    throw "'flutter build windows --no-pub --$Mode' failed (exit code $code)"
  }
} finally { Pop-Location }

Write-Step "Packaging"
$runner = Get-ChildItem (Join-Path $AppDir "build\windows") -Directory |
  ForEach-Object { Join-Path $_.FullName "runner\$config" } |
  Where-Object { Test-Path (Join-Path $_ "easy_mam.exe") } | Select-Object -First 1
if (-not $runner) { throw "easy_mam.exe was not found under app\build\windows." }
$arch = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $runner))

$name = "easy_mam-$(Get-AppVersion)-windows-$arch"
$dest = Join-Path $DistRoot "windows"
New-CleanDirectory $dest
$folder = Join-Path $dest $name
Copy-Item -Recurse $runner $folder
if ($Mode -ne "debug") { Copy-VCRuntime $vs $folder }
Compress-Archive -Path $folder -DestinationPath (Join-Path $dest "$name.zip")

$setup = $null
if ($Mode -eq "release" -and $arch -eq "x64" -and -not $NoInstaller) {
  $iscc = Get-InnoSetupCompiler
  if ($iscc) {
    Write-Step "Building the installer"
    Write-Host "    $iscc"
    Invoke-Native $iscc @(
      "/Q",
      "/DAppVersion=$(Get-AppVersion)",
      "/DAppDir=$folder",
      "/DOutputDir=$dest",
      "/DOutputName=$name-setup",
      (Join-Path $AppDir "windows\installer\easy_mam.iss"))
    $setup = "$name-setup.exe"
  } else {
    Write-Note "No installer: Inno Setup was not found. Install it once, then build again:"
    Write-Note "  winget install JRSoftware.InnoSetup"
  }
}

Write-Host ""
Write-Host "Windows build ready in $dest" -ForegroundColor Green
Write-Host "    $name\  (the app; run easy_mam.exe)"
Write-Host "    $name.zip"
if ($setup) { Write-Host "    $setup  (installer)" }
