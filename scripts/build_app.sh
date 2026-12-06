#!/bin/bash
# Compila o MacVeyra (arm64, Release) e monta dist/MacVeyra.app.
# Uso: scripts/build_app.sh [--debug]
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
[[ "${1:-}" == "--debug" ]] && CONFIG=debug

VERSION=$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/MacVeyraCore/Identity/AppIdentity.swift)
BUILD=$(sed -n 's/.*static let build = "\(.*\)".*/\1/p' Sources/MacVeyraCore/Identity/AppIdentity.swift)
BUNDLE_ID=$(sed -n 's/.*static let bundleIdentifier = "\(.*\)".*/\1/p' Sources/MacVeyraCore/Identity/AppIdentity.swift)

swift build -c "$CONFIG" --arch arm64 --product MacVeyra
swift build -c "$CONFIG" --arch arm64 --product macveyra
BIN=$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)

APP=dist/MacVeyra.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/MacVeyra" "$APP/Contents/MacOS/MacVeyra"
cp "$BIN/macveyra" "$APP/Contents/Resources/macveyra"
# Pacotes de recursos do SwiftPM (catálogo JSON).
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done

cat > "$APP/Contents/Info.plist" <<PLIST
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
codesign --force --deep --sign - "$APP"
echo "Pronto: $APP (versão $VERSION, build $BUILD)"
