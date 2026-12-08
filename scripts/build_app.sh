#!/bin/bash
# Compila o DebloatCore (arm64, Release) e monta dist/DebloatCore.app.
# Uso: scripts/build_app.sh [--debug]
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || {
  echo "A montagem do .app exige macOS arm64." >&2
  exit 1
}

CONFIG=release
[[ "${1:-}" == "--debug" ]] && CONFIG=debug

VERSION=$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/MacVeyraCore/Identity/AppIdentity.swift)
BUILD=$(sed -n 's/.*static let build = "\(.*\)".*/\1/p' Sources/MacVeyraCore/Identity/AppIdentity.swift)
BUNDLE_ID=$(sed -n 's/.*static let bundleIdentifier = "\(.*\)".*/\1/p' Sources/MacVeyraCore/Identity/AppIdentity.swift)

swift build -c "$CONFIG" --arch arm64 --product DebloatCoreApp
swift build -c "$CONFIG" --arch arm64 --product debloatcore
swift build -c "$CONFIG" --arch arm64 --product macveyra
BIN=$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)

APP=dist/DebloatCore.app
mkdir -p dist
STAGE=$(mktemp -d dist/.build.XXXXXX)
trap 'rm -rf "$STAGE"' EXIT
STAGED_APP="$STAGE/DebloatCore.app"
mkdir -p "$STAGED_APP/Contents/"{MacOS,Helpers,Resources}
cp "$BIN/DebloatCoreApp" "$STAGED_APP/Contents/MacOS/DebloatCoreApp"
cp "$BIN/debloatcore" "$STAGED_APP/Contents/Helpers/debloatcore"
cp "$BIN/macveyra" "$STAGED_APP/Contents/Helpers/macveyra"
cp -R "$BIN/DebloatCore_MacVeyraCore.bundle" "$STAGED_APP/Contents/Resources/"
ICONSET="$STAGE/AppIcon.iconset"
mkdir -p "$ICONSET"
for SIZE in 16 32 128 256 512; do
  sips -z "$SIZE" "$SIZE" Assets/AppIcon.png --out "$ICONSET/icon_${SIZE}x${SIZE}.png" >/dev/null
  DOUBLE_SIZE=$((SIZE * 2))
  sips -z "$DOUBLE_SIZE" "$DOUBLE_SIZE" Assets/AppIcon.png --out "$ICONSET/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$STAGED_APP/Contents/Resources/AppIcon.icns"

cat > "$STAGED_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>DebloatCore</string>
  <key>CFBundleDisplayName</key><string>DebloatCore</string>
  <key>CFBundleIconFile</key><string>AppIcon.icns</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>DebloatCoreApp</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>pt-BR</string><string>en</string></array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>O DebloatCore pede ao Finder para esvaziar a Lixeira quando você manda.</string>
  <key>NSHumanReadableCopyright</key><string>© Anglersondev</string>
</dict>
</plist>
PLIST

# Assinatura ad hoc (sem Developer ID). Para distribuir sem aviso do Gatekeeper
# consulte docs/VALIDACAO.md sobre Developer ID e notarização.
plutil -lint "$STAGED_APP/Contents/Info.plist"
codesign --force --sign - "$STAGED_APP/Contents/Helpers/debloatcore"
codesign --force --sign - "$STAGED_APP/Contents/Helpers/macveyra"
codesign --force --sign - "$STAGED_APP"
codesign --verify --deep --strict "$STAGED_APP"
"$STAGED_APP/Contents/Helpers/debloatcore" profiles > /dev/null
"$STAGED_APP/Contents/Helpers/macveyra" profiles > /dev/null
rm -rf "$APP"
mv "$STAGED_APP" "$APP"
echo "Pronto: $APP (versão $VERSION, build $BUILD)"
