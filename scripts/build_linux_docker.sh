#!/usr/bin/env bash
# Build the Linux desktop app inside a Docker container into dist/linux (folder + .tar.gz).
# Works on macOS and Linux hosts; on Windows use build-linux.cmd (scripts/build_linux.ps1).
#   scripts/build_linux_docker.sh                 x64 release (emulated, slow, on Apple Silicon)
#   ARCH=arm64 scripts/build_linux_docker.sh      arm64 (native on Apple Silicon)
#   scripts/build_linux_docker.sh debug
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mode="${1:-release}"
arch="${ARCH:-x64}"
case "$arch" in
  x64) platform=linux/amd64 ;;
  arm64) platform=linux/arm64 ;;
  *) echo "ARCH must be x64 or arm64"; exit 1 ;;
esac
docker info >/dev/null 2>&1 || { echo "Docker is not running: start Docker Desktop and try again."; exit 1; }

# Flutter/pub mirrors set in this shell (docs/building.md) are used in the container too.
build_args=() env_args=()
[[ -n "${FLUTTER_STORAGE_BASE_URL:-}" ]] &&
  build_args+=(--build-arg "FLUTTER_STORAGE_BASE_URL=$FLUTTER_STORAGE_BASE_URL") &&
  env_args+=(-e "FLUTTER_STORAGE_BASE_URL=$FLUTTER_STORAGE_BASE_URL")
[[ -n "${PUB_HOSTED_URL:-}" ]] && env_args+=(-e "PUB_HOSTED_URL=$PUB_HOSTED_URL")

image="easymam-linux-build:$arch"
docker build --platform "$platform" -t "$image" ${build_args[@]+"${build_args[@]}"} "$root/tools/docker/linux"
mkdir -p "$root/dist/linux"
docker run --rm --platform "$platform" \
  -v "$root:/src:ro" \
  -v "$root/dist/linux:/out" \
  -v "easymam-linux-work-$arch:/work" \
  -v "easymam-linux-pub-$arch:/root/.pub-cache" \
  -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
  ${env_args[@]+"${env_args[@]}"} \
  "$image" "$mode"
