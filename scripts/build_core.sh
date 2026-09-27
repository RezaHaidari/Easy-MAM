#!/usr/bin/env bash
# Build and test the C++ core.
#   scripts/build_core.sh              build + run tests (core/build)
#   scripts/build_core.sh macos        also copy the runtime dylibs into the Flutter plugin (macOS)
# Extra CMake options: EMAI_CORE_CMAKE_ARGS="-DGGML_CUDA=ON -DEMAI_ORT_FLAVOR=cuda" scripts/build_core.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/core/build"

# Use the virtualenv created by bootstrap.sh for the test-fixture generator.
py_args=()
[[ -x "$root/.venv/bin/python" ]] && py_args=(-DPython3_EXECUTABLE="$root/.venv/bin/python")

# shellcheck disable=SC2086
cmake -S "$root/core" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release ${py_args[@]+"${py_args[@]}"} ${EMAI_CORE_CMAKE_ARGS:-}
cmake --build "$build" --parallel
ctest --test-dir "$build" --output-on-failure

if [[ "${1:-}" == "macos" ]]; then
  dest="$root/packages/emai_engine/macos/Libraries"
  cmake --install "$build" --component emai_runtime --prefix "$build/dist"
  mkdir -p "$dest"
  cp -f "$build"/dist/lib/*.dylib "$dest/"
  echo "copied runtime libraries to $dest"
fi
