#!/bin/bash
# Builds a signed release and packs it into dist/MacSpace-<version>.dmg.
# Usage: scripts/release.sh            (needs scripts/make-cert.sh run once)
#        scripts/release.sh --adhoc    (test the packaging without the certificate)
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="Mac Space Signing"

if [ "${1:-}" = "--adhoc" ]; then
  unset MACSPACE_SIGN_ID
elif security find-identity -v -p codesigning | grep -q "\"$NAME\""; then
  export MACSPACE_SIGN_ID="$NAME"
else
  echo "No signing certificate yet. Run scripts/make-cert.sh once, then try again."
  exit 1
fi

scripts/build-app.sh release
codesign --verify --strict "build/Mac Space.app"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "build/Mac Space.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp docs/HOW-TO-OPEN.txt "$STAGE/How to open.txt"

mkdir -p dist
DMG="dist/MacSpace-$VERSION.dmg"
hdiutil create -quiet -volname "Mac Space" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
echo "Made $DMG ($(du -h "$DMG" | cut -f1))"
echo "To publish:  gh release create v$VERSION \"$DMG\" --title \"Mac Space $VERSION\" --notes-file docs/HOW-TO-OPEN.txt"
