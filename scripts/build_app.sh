#!/usr/bin/env bash
# Build the desktop app for the current OS (the core is compiled as part of it).
#   scripts/build_app.sh            release build
#   scripts/build_app.sh debug      debug build
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mode="${1:-release}"
"$root/scripts/sync_assets.sh"
cd "$root/app"
flutter pub get
case "$(uname -s)" in
  Linux)  flutter build linux "--$mode" ;;
  Darwin) "$root/scripts/build_core.sh" macos && flutter build macos "--$mode" ;;
  *) echo "On Windows use scripts/build_app.ps1"; exit 1 ;;
esac
