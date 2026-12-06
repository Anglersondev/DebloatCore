#!/bin/bash
# Compila o MacVeyra (arm64, Release) e monta dist/MacVeyra.app.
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

swift build -c "$CONFIG" --arch arm64 --product MacVeyraApp
swift build -c "$CONFIG" --arch arm64 --product macveyra
BIN=$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)

APP=dist/MacVeyra.app
mkdir -p dist
STAGE=$(mktemp -d dist/.build.XXXXXX)
trap 'rm -rf "$STAGE"' EXIT
STAGED_APP="$STAGE/MacVeyra.app"
mkdir -p "$STAGED_APP/Contents/"{MacOS,Helpers,Resources}
cp "$BIN/MacVeyraApp" "$STAGED_APP/Contents/MacOS/MacVeyra"
cp "$BIN/macveyra" "$STAGED_APP/Contents/Helpers/macveyra"
cp -R "$BIN/MacVeyra_MacVeyraCore.bundle" "$STAGED_APP/Contents/Resources/"

cat > "$STAGED_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>MacVeyra</string>
  <key>CFBundleDisplayName</key><string>MacVeyra</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>MacVeyra</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>CFBundleLocalizations</key><array><string>pt-BR</string><string>en</string></array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© Anglersondev</string>
</dict>
</plist>
PLIST

# Assinatura ad hoc (sem Developer ID). Para distribuir sem aviso do Gatekeeper
# é preciso Developer ID + notarização; veja docs/DISTRIBUICAO.md.
plutil -lint "$STAGED_APP/Contents/Info.plist"
codesign --force --sign - "$STAGED_APP/Contents/Helpers/macveyra"
codesign --force --sign - "$STAGED_APP"
codesign --verify --deep --strict "$STAGED_APP"
"$STAGED_APP/Contents/Helpers/macveyra" profiles > /dev/null
rm -rf "$APP"
mv "$STAGED_APP" "$APP"
echo "Pronto: $APP (versão $VERSION, build $BUILD)"
