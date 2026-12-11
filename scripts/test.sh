#!/bin/bash
# Runs the unit tests. With only the Command Line Tools (no Xcode), Swift Testing's macro
# plugin sits in a subfolder the compiler doesn't search, so point it there.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
PLUGINS="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
EXTRA=()
if [ -d "$PLUGINS" ]; then
  EXTRA=(-Xswiftc -plugin-path -Xswiftc "$PLUGINS")
fi
swift test "${EXTRA[@]}" "$@"
