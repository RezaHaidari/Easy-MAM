#!/usr/bin/env bash
# Build and test the C++ core.
#   scripts/build_core.sh              build + run tests (core/build)
#   scripts/build_core.sh macos        also copy the runtime dylibs into the Flutter plugin (macOS),
#                                      with FFmpeg built from source (LGPL) and linked into libemai,
#                                      so the app needs no Homebrew (EMAI_SYSTEM_FFMPEG=1: Homebrew's)
# Extra CMake options: EMAI_CORE_CMAKE_ARGS="-DGGML_CUDA=ON -DEMAI_ORT_FLAVOR=cuda" scripts/build_core.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/core/build"

# Use the virtualenv created by bootstrap.sh for the test-fixture generator.
py_args=()
[[ -x "$root/.venv/bin/python" ]] && py_args=(-DPython3_EXECUTABLE="$root/.venv/bin/python")

# The Mac app ships FFmpeg inside libemai: an LGPL static build (as for iOS), not Homebrew's
# (GPL, and only on Macs that have it). Kept in the CMake cache for later builds of core/build.
ff_args=()
if [[ "${1:-}" == "macos" && -z "${EMAI_SYSTEM_FFMPEG:-}" ]]; then
  "$root/scripts/ios/build_ffmpeg.sh" "$build/ffmpeg" macosx
  ff_args=(-DFFMPEG_ROOT="$build/ffmpeg/macosx")
fi

# shellcheck disable=SC2086
cmake -S "$root/core" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release ${py_args[@]+"${py_args[@]}"} ${ff_args[@]+"${ff_args[@]}"} ${EMAI_CORE_CMAKE_ARGS:-}
cmake --build "$build" --parallel
ctest --test-dir "$build" --output-on-failure

if [[ "${1:-}" == "macos" ]]; then
  dest="$root/packages/emai_engine/macos/Libraries"
  cmake --install "$build" --component emai_runtime --prefix "$build/dist"
  mkdir -p "$dest"
  cp -f "$build"/dist/lib/*.dylib "$dest/"
  echo "copied runtime libraries to $dest"
fi
