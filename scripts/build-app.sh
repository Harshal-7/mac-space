#!/bin/bash
# Builds "Mac Space.app" into ./build without Xcode.
# Usage: scripts/build-app.sh [debug|release]   (default: release)
# Signing: set MACSPACE_SIGN_ID to a certificate name to sign with it; otherwise ad-hoc ("-").
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh

CONFIG="${1:-release}"
swift build -c "$CONFIG" --product MacSpace

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
APP="build/Mac Space.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/MacSpace" "$APP/Contents/MacOS/MacSpace"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist"
fi

# Use the "Mac Space Signing" certificate from scripts/make-cert.sh when it exists. A fixed signature keeps
# Full Disk Access turned on across rebuilds; ad-hoc ("-") changes every build, so macOS forgets the setting.
if [ -z "${MACSPACE_SIGN_ID:-}" ] && security find-identity -v -p codesigning | grep -q '"Mac Space Signing"'; then
  MACSPACE_SIGN_ID="Mac Space Signing"
fi
SIGN_ID="${MACSPACE_SIGN_ID:--}"
codesign --force --sign "$SIGN_ID" --identifier io.github.harshal-7.macspace "$APP"
echo "Built: $APP (signed with: $SIGN_ID)"
