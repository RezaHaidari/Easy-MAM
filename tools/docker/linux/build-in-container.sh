#!/usr/bin/env bash
# Runs inside the Linux build container. Copies the read-only checkout at /src into the
# /work volume (so build caches survive and never mix with the host's), builds the app
# and writes the bundle and a .tar.gz to /out.
set -euo pipefail
mode="${1:-release}"

echo "==> Copying the sources"
# Excluded folders are neither copied nor deleted, so /work keeps its own build caches.
rsync -a --delete \
  --exclude .git/ --exclude build/ --exclude 'build-*/' --exclude .dart_tool/ --exclude ephemeral/ \
  --exclude .flutter-plugins --exclude .flutter-plugins-dependencies \
  --exclude .venv/ --exclude /dist/ --exclude /.deps/ --exclude .gradle/ --exclude Pods/ \
  --exclude packages/emai_engine/ios/Frameworks/ \
  /src/ /work/
# A Windows checkout may have CRLF line endings and no executable bits.
find /work/scripts -name '*.sh' -exec sed -i 's/\r$//' {} + -exec chmod +x {} +

cd /work
scripts/build_app.sh "$mode"

case "$(uname -m)" in
  x86_64) arch=x64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) echo "unsupported CPU: $(uname -m)"; exit 1 ;;
esac
version="$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' app/pubspec.yaml)"
name="easy_mam-$version-linux-$arch"

echo "==> Packaging $name"
rm -rf "/out/$name" "/out/$name.tar.gz"
cp -a "app/build/linux/$arch/$mode/bundle" "/out/$name"
tar -C /out -czf "/out/$name.tar.gz" "$name"
# Give the files to the host user on Linux hosts (Docker Desktop maps ownership itself).
if [[ -n "${HOST_UID:-}" ]]; then chown -R "$HOST_UID:${HOST_GID:-$HOST_UID}" "/out/$name" "/out/$name.tar.gz"; fi
echo "Linux build ready: dist/linux/$name (and $name.tar.gz)"
