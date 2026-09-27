#!/usr/bin/env bash
# Copy the repository's config/ (model catalog, pipeline defaults, prompts)
# into the Flutter app's bundled assets. Run after editing anything in config/.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
rm -rf "$root/app/assets/config"
mkdir -p "$root/app/assets/config"
cp -R "$root/config/." "$root/app/assets/config/"
echo "synced config/ -> app/assets/config/"
