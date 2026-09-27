#!/usr/bin/env bash
# Install build prerequisites on Linux (apt) or macOS (Homebrew), plus a Python
# virtualenv (.venv) with the packages used to generate test fixtures.
# Flutter itself is not installed here: https://docs.flutter.dev/get-started/install
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"

case "$(uname -s)" in
  Linux)
    sudo apt-get update
    sudo apt-get install -y build-essential cmake ninja-build pkg-config clang \
      libavformat-dev libavcodec-dev libavutil-dev libswscale-dev libswresample-dev ffmpeg \
      libgtk-3-dev libmpv-dev python3 python3-venv
    ;;
  Darwin)
    command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }
    # Install only what is missing; never upgrade existing formulae (keeps the
    # script from failing on unrelated Homebrew upgrade problems).
    for f in cmake ninja pkgconf ffmpeg; do
      brew list --formula "$f" >/dev/null 2>&1 || brew install "$f"
    done
    command -v python3 >/dev/null || brew install python
    ;;
  *)
    echo "On Windows use scripts/build_core.ps1 (see docs/building.md)"; exit 1 ;;
esac

# Python packages for test fixtures, isolated from the system Python (PEP 668).
python3 -m venv "$root/.venv"
"$root/.venv/bin/pip" install --quiet --upgrade pip
"$root/.venv/bin/pip" install --quiet numpy onnx sentencepiece
echo "Prerequisites installed. Next: scripts/build_core.sh && scripts/build_app.sh"
