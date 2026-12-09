#!/usr/bin/env bash
# Build static FFmpeg libraries for iOS (device and Apple Silicon simulator) or macOS.
#   scripts/ios/build_ffmpeg.sh [out_dir] [slice...]
#     out_dir  default: core/build-ios/ffmpeg
#     slice    iphoneos, iphonesimulator (default: both) or macosx (scripts/build_core.sh macos)
# Result: <out_dir>/<slice>/{include,lib}.
# LGPL only (no GPL/non-free parts); VideoToolbox/AudioToolbox for hardware decoding
# and the H.264 proxy encoder. Rebuilds a slice only when its stamp is missing.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="${1:-$root/core/build-ios/ffmpeg}"
version="${EMAI_FFMPEG_VERSION:-9.0.2}"
min_ios="${EMAI_IOS_MIN:-26.0}"
min_macos="${EMAI_MACOS_MIN:-14.0}"
jobs="$(sysctl -n hw.ncpu)"

src="$out/src/ffmpeg-$version"
if [[ ! -f "$src/configure" ]]; then
  mkdir -p "$out/src"
  echo "downloading FFmpeg $version"
  curl -fL "https://ffmpeg.org/releases/ffmpeg-$version.tar.xz" -o "$out/src/ffmpeg.tar.xz"
  tar -xf "$out/src/ffmpeg.tar.xz" -C "$out/src"
  rm "$out/src/ffmpeg.tar.xz"
fi

build_slice() {
  local sdk="$1" target="$2"
  local prefix="$out/$sdk"
  local stamp="$prefix/.complete-$version-$target"
  [[ -f "$stamp" ]] && { echo "FFmpeg $sdk: up to date"; return; }
  local sysroot cc
  sysroot="$(xcrun --sdk "$sdk" --show-sdk-path)"
  cc="$(xcrun --sdk "$sdk" -f clang)"
  local flags="-arch arm64 -target $target -isysroot $sysroot -O3"
  local work="$out/work-$sdk"
  rm -rf "$work" "$prefix"
  mkdir -p "$work"
  (
    cd "$work"
    "$src/configure" \
      --prefix="$prefix" \
      --enable-cross-compile --target-os=darwin --arch=aarch64 \
      --cc="$cc" --as="$cc" --sysroot="$sysroot" \
      --extra-cflags="$flags" --extra-ldflags="$flags" \
      --enable-static --disable-shared --enable-pic \
      --disable-programs --disable-doc --disable-debug \
      --disable-network --disable-avdevice --disable-avfilter \
      --disable-autodetect --enable-videotoolbox --enable-audiotoolbox --enable-zlib \
      --disable-encoders --enable-encoder=h264_videotoolbox,aac \
      --disable-muxers --enable-muxer=mp4,mov \
      --disable-protocols --enable-protocol=file \
      --disable-bsfs --enable-bsf=h264_mp4toannexb,hevc_mp4toannexb,aac_adtstoasc,extract_extradata \
      --disable-devices --disable-filters
    make -j"$jobs"
    make install
  )
  rm -rf "$work"
  touch "$stamp"
  echo "FFmpeg $sdk: $prefix"
}

slices=("${@:2}")
[[ ${#slices[@]} -eq 0 ]] && slices=(iphoneos iphonesimulator)
for slice in "${slices[@]}"; do
  case "$slice" in
    iphoneos) build_slice iphoneos "arm64-apple-ios$min_ios" ;;
    iphonesimulator) build_slice iphonesimulator "arm64-apple-ios$min_ios-simulator" ;;
    macosx) build_slice macosx "arm64-apple-macos$min_macos" ;;
    *) echo "unknown slice: $slice"; exit 1 ;;
  esac
done
