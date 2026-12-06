#!/bin/bash
# Gera dist/MacVeyra-<versão>.dmg e o checksum SHA-256 a partir de dist/MacVeyra.app.
set -euo pipefail
cd "$(dirname "$0")/.."
APP=dist/MacVeyra.app
[ -d "$APP" ] || { echo "Rode scripts/build_app.sh antes." >&2; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")
DMG="dist/MacVeyra-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "MacVeyra $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
(cd dist && shasum -a 256 "$(basename "$DMG")" > SHA256SUMS.txt)
cat dist/SHA256SUMS.txt
