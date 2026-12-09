#!/usr/bin/env bash
# Build the Android app (APK and, for release, an App Bundle) into dist/android.
#   scripts/build_android.sh                    universal APK + AAB
#   scripts/build_android.sh release --split-per-abi
#   scripts/build_android.sh debug
# On Windows use build-android.cmd (scripts/build_android.ps1).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mode="${1:-release}"
shift || true
"$root/scripts/sync_assets.sh"
cd "$root/app"
flutter pub get || { echo "pub.dev unreachable: using the local package cache"; flutter pub get --offline; }
rm -rf build/app/outputs/flutter-apk
# No --no-pub: Flutter regenerates the plugin registrant for the build mode only in its own
# pub step, and a debug-mode one names test-only plugins (integration_test) release leaves out.
flutter build apk "--$mode" "$@"
[[ "$mode" == release ]] && flutter build appbundle --release

version="$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)"
dest="$root/dist/android"
rm -rf "$dest" && mkdir -p "$dest"
for apk in build/app/outputs/flutter-apk/app*-"$mode".apk; do
  name="$(basename "$apk")"
  cp "$apk" "$dest/easy_mam-$version-${name#app-}"
done
[[ "$mode" == release ]] && cp build/app/outputs/bundle/release/app-release.aab "$dest/easy_mam-$version-release.aab"
[[ "$mode" == release && ! -f android/key.properties ]] &&
  echo "note: signed with the debug key (add app/android/key.properties for your own key, see docs/building.md)"
ls -lh "$dest"
