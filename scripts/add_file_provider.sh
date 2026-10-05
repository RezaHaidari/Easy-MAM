#!/bin/bash
# Runs add_file_provider.rb with CocoaPods' Ruby and gems (which include xcodeproj).
set -euo pipefail
pod_bin=$(sed -n 's/.*exec "\([^"]*\/bin\/pod\)".*/\1/p' "$(command -v pod)")
libexec=$(dirname "$(dirname "$pod_bin")")
ruby_bin=$(head -1 "$pod_bin" | sed 's/^#! *//; s/ .*//')
[ -x "$ruby_bin" ] || ruby_bin=ruby
ruby_gems=$("$ruby_bin" -e 'print Gem.path.join(":")')
GEM_HOME="$libexec" GEM_PATH="$libexec:$ruby_gems" "$ruby_bin" "$(dirname "$0")/add_file_provider.rb" "$@"
