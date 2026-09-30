#!/usr/bin/env bash
# Build the C++ core for iOS as packages/emai_engine/ios/Frameworks/emai.xcframework
# (device arm64 + Apple Silicon simulator), with FFmpeg, ONNX Runtime, llama.cpp and
# whisper.cpp linked in.
#   scripts/build_ios.sh           build the xcframework
#   scripts/build_ios.sh test      also build the core tests for the simulator and run
#                                  them in a booted iOS simulator (xcrun simctl spawn)
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
min_ios="${EMAI_IOS_MIN:-26.0}"
build="$root/core/build-ios"
with_tests=OFF
[[ "${1:-}" == "test" ]] && with_tests=ON

"$root/scripts/ios/build_ffmpeg.sh" "$build/ffmpeg"

# Reuse the dependency sources a desktop build already fetched (same pinned versions)
# instead of cloning them again for each slice.
reuse=()
for dep in llama_cpp whisper_cpp sentencepiece nlohmann_json stb doctest; do
  src="$root/core/build/_deps/$dep-src"
  upper="$(echo "$dep" | tr '[:lower:]' '[:upper:]')"
  [[ -d "$src" ]] && reuse+=("-DFETCHCONTENT_SOURCE_DIR_$upper=$src")
done

configure_and_build() {
  local sdk="$1" tests="$2"
  cmake -S "$root/core" -B "$build/$sdk" -G Ninja ${reuse[@]+"${reuse[@]}"} \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$sdk" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$min_ios" \
    -DFFMPEG_ROOT="$build/ffmpeg/$sdk" \
    -DEMAI_BUILD_CLI="$tests" \
    -DEMAI_BUILD_TESTS="$tests" \
    ${EMAI_CORE_CMAKE_ARGS:-}
  cmake --build "$build/$sdk" --parallel
}

configure_and_build iphoneos OFF
configure_and_build iphonesimulator "$with_tests"

out="$root/packages/emai_engine/ios/Frameworks/emai.xcframework"
rm -rf "$out"
mkdir -p "$(dirname "$out")"
xcodebuild -create-xcframework \
  -framework "$build/iphoneos/emai.framework" \
  -framework "$build/iphonesimulator/emai.framework" \
  -output "$out"
echo "built $out"

if [[ "$with_tests" == ON ]]; then
  py="python3"
  [[ -x "$root/.venv/bin/python" ]] && py="$root/.venv/bin/python"
  "$py" "$root/tools/testdata/make_fixtures.py" --out "$build/iphonesimulator/fixtures"
  device="$(xcrun simctl list devices booted | grep -Eo '[0-9A-F-]{36}' | head -1 || true)"
  if [[ -z "$device" ]]; then
    echo "boot an iOS simulator to run the tests (xcrun simctl boot <device>)"; exit 1
  fi
  xcrun simctl spawn "$device" "$build/iphonesimulator/tests/emai_tests"
fi
