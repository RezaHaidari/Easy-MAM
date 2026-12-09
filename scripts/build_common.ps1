# Helpers shared by the Windows build scripts (dot-sourced; Windows PowerShell 5.1+).
$ErrorActionPreference = "Stop"
# Invoke-WebRequest is very slow with the progress bar in Windows PowerShell 5.1.
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$RepoRoot = Split-Path -Parent $PSScriptRoot
$AppDir = Join-Path $RepoRoot "app"
$DistRoot = Join-Path $RepoRoot "dist"

function Write-Step([string]$Text) {
  Write-Host ""
  Write-Host "==> $Text" -ForegroundColor Cyan
}

function Write-Note([string]$Text) { Write-Host "    $Text" -ForegroundColor Yellow }

# Runs a native command and stops on a non-zero exit code (Windows PowerShell does not).
function Invoke-Native {
  param([Parameter(Mandatory = $true)][string]$Exe, [string[]]$Arguments = @())
  & $Exe @Arguments
  if ($LASTEXITCODE -ne 0) { throw "'$Exe $($Arguments -join ' ')' failed (exit code $LASTEXITCODE)" }
}

function Assert-Command([string]$Name, [string]$Hint) {
  if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) { throw "$Name was not found on PATH. $Hint" }
}

function Assert-Flutter {
  Assert-Command "flutter" "Install Flutter (https://docs.flutter.dev/get-started/install/windows) and add its bin folder to PATH."
}

# The app version without the build number, e.g. 0.1.0.
function Get-AppVersion {
  $m = Select-String -Path (Join-Path $AppDir "pubspec.yaml") -Pattern '^version:\s*([^+\s]+)' | Select-Object -First 1
  if ($m) { return $m.Matches[0].Groups[1].Value }
  return "0.0.0"
}

# Same as scripts/sync_assets.sh: config/ -> app/assets/config/.
function Sync-Config {
  Write-Step "Copying config/ into the app's assets"
  $dest = Join-Path $AppDir "assets\config"
  Remove-Item -Recurse -Force $dest -ErrorAction SilentlyContinue
  Copy-Item -Recurse (Join-Path $RepoRoot "config") $dest
}

# pub.dev can refuse some networks (HTTP 403): fall back to the local package cache.
function Invoke-PubGet {
  Write-Step "Getting Dart packages"
  Push-Location $AppDir
  try {
    & flutter pub get
    if ($LASTEXITCODE -ne 0) {
      Write-Note "pub.dev unreachable: using the local package cache"
      Invoke-Native "flutter" @("pub", "get", "--offline")
    }
  } finally { Pop-Location }
}

# Flutter links plugins with symlinks, which Windows allows only in Developer Mode (or as admin).
function Test-SymlinkSupport {
  $key = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock"
  $dev = (Get-ItemProperty -Path $key -Name AllowDevelopmentWithoutDevLicense -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense
  $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  if ($dev -ne 1 -and -not $admin) {
    Write-Note "Developer Mode looks off. Flutter needs it for plugin symlinks: Settings > System > For developers > Developer Mode."
  }
}

# CMake clones llama.cpp and whisper.cpp with git; some llama.cpp files are deeper than
# Windows' 260-character limit. Turn on git's long-path support for this build's git calls only
# (environment config, git 2.31+), leaving the user's git config untouched.
function Enable-GitLongPaths {
  $n = 0
  if ($env:GIT_CONFIG_COUNT) { $n = [int]$env:GIT_CONFIG_COUNT }
  Set-Item "env:GIT_CONFIG_KEY_$n" "core.longpaths"
  Set-Item "env:GIT_CONFIG_VALUE_$n" "true"
  $env:GIT_CONFIG_COUNT = "$($n + 1)"
}

# Native dependencies (llama.cpp, ONNX Runtime) unpack into deep folders.
function Test-LongPaths {
  $v = (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem" -Name LongPathsEnabled -ErrorAction SilentlyContinue).LongPathsEnabled
  if ($v -ne 1) {
    Write-Note "Windows long paths are off. If the build fails with 'path too long' or 'Filename too long',"
    Write-Note "turn them on once in an administrator PowerShell, then reboot:"
    Write-Note "  New-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force"
  }
}

function New-CleanDirectory([string]$Path) {
  Remove-Item -Recurse -Force $Path -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force -Path $Path | Out-Null
}
