#!/usr/bin/env bash
# Build the desktop app for the current OS (the core is compiled as part of it).
#   scripts/build_app.sh            release build
#   scripts/build_app.sh debug      debug build
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mode="${1:-release}"
"$root/scripts/sync_assets.sh"
cd "$root/app"
# pub.dev can refuse some networks (HTTP 403, e.g. on its security-advisory lookup);
# the packages are then taken from the local cache.
flutter pub get || { echo "pub.dev unreachable: using the local package cache"; flutter pub get --offline; }
case "$(uname -s)" in
  Linux)  flutter build linux --no-pub "--$mode" ;;
  Darwin) "$root/scripts/build_core.sh" macos && flutter build macos --no-pub "--$mode" ;;
  *) echo "On Windows use scripts/build_app.ps1"; exit 1 ;;
esac
