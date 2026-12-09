# Build the Linux desktop app on Windows, inside a Docker container (Docker Desktop with
# Linux containers), into dist\linux: a folder and a .tar.gz.
#   .\scripts\build_linux.ps1                 x64 release
#   .\scripts\build_linux.ps1 -Arch arm64     needs a host that runs arm64 containers
# The first run builds the image (~10 min); later runs reuse it and the build caches.
param(
  [ValidateSet("x64", "arm64")][string]$Arch = "x64",
  [ValidateSet("release", "debug", "profile")][string]$Mode = "release"
)
. (Join-Path $PSScriptRoot "build_common.ps1")

Assert-Command "docker" "Install Docker Desktop (https://www.docker.com/products/docker-desktop/) with the WSL 2 backend."
& docker info *> $null
if ($LASTEXITCODE -ne 0) { throw "Docker is installed but not running: start Docker Desktop (Linux containers) and try again." }

$platform = if ($Arch -eq "x64") { "linux/amd64" } else { "linux/arm64" }
$image = "easymam-linux-build:$Arch"

# Flutter/pub mirrors set on this PC (docs/building.md) are used in the container too.
$buildArgs = @()
$envArgs = @()
foreach ($name in @("FLUTTER_STORAGE_BASE_URL", "PUB_HOSTED_URL")) {
  $value = [Environment]::GetEnvironmentVariable($name)
  if ($value) {
    $envArgs += @("-e", "$name=$value")
    if ($name -eq "FLUTTER_STORAGE_BASE_URL") { $buildArgs += @("--build-arg", "$name=$value") }
  }
}

Write-Step "Preparing the build image ($image)"
Invoke-Native "docker" (@("build", "--platform", $platform, "-t", $image) + $buildArgs + @((Join-Path $RepoRoot "tools\docker\linux")))

Write-Step "Building the $Mode Linux app in the container"
$out = Join-Path $DistRoot "linux"
New-Item -ItemType Directory -Force -Path $out | Out-Null
Invoke-Native "docker" (@(
  "run", "--rm", "--platform", $platform,
  "-v", "${RepoRoot}:/src:ro",
  "-v", "${out}:/out",
  "-v", "easymam-linux-work-${Arch}:/work",
  "-v", "easymam-linux-pub-${Arch}:/root/.pub-cache") + $envArgs + @($image, $Mode))

Write-Host ""
Write-Host "Linux build ready: $out" -ForegroundColor Green
