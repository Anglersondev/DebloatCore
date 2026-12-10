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
mkdir -p "$STAGED_APP/Contents/"{MacOS,Helpers,Resources,Library/LaunchAgents}
cp "$BIN/DebloatCoreApp" "$STAGED_APP/Contents/MacOS/DebloatCoreApp"
cp "$BIN/debloatcore" "$STAGED_APP/Contents/Helpers/DebloatCore"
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

# Agente "Manter o perfil", registrado pelo app com SMAppService: aparece em
# Itens de Início com o nome e o ícone do DebloatCore, nunca como item solto.
AGENT_LABEL=$(sed -n 's/.*static let label = "\(.*\)".*/\1/p' Sources/MacVeyraSystem/LoginAgent.swift)
cat > "$STAGED_APP/Contents/Library/LaunchAgents/$AGENT_LABEL.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${AGENT_LABEL}</string>
  <key>AssociatedBundleIdentifiers</key><array><string>${BUNDLE_ID}</string></array>
  <key>BundleProgram</key><string>Contents/Helpers/DebloatCore</string>
  <key>ProgramArguments</key><array><string>DebloatCore</string><string>reapply</string><string>--apply</string><string>--log</string></array>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>Nice</key><integer>10</integer>
</dict>
</plist>
PLIST
plutil -lint "$STAGED_APP/Contents/Library/LaunchAgents/$AGENT_LABEL.plist"

# Assinatura: usa a identidade local estável "Anglerson Local Signing" quando
# ela existe (a mesma do MacUtils Suite), para o macOS reconhecer o mesmo app a
# cada build em Itens de Início e nas permissões; senão, ad hoc. Para distribuir
# sem aviso do Gatekeeper consulte docs/VALIDACAO.md sobre Developer ID.
plutil -lint "$STAGED_APP/Contents/Info.plist"
SIGN_ID="-"
LOCAL_IDENTITY="Anglerson Local Signing"
security unlock-keychain -p anglerson-signing \
  "$HOME/Library/Keychains/anglerson-signing.keychain-db" 2>/dev/null || true
PROBE=$(mktemp "$STAGE/probe.XXXXXX")
cp /bin/echo "$PROBE"
if codesign --force --sign "$LOCAL_IDENTITY" "$PROBE" >/dev/null 2>&1; then
  SIGN_ID="$LOCAL_IDENTITY"
fi
rm -f "$PROBE"
codesign --force --sign "$SIGN_ID" "$STAGED_APP/Contents/Helpers/DebloatCore"
codesign --force --sign "$SIGN_ID" "$STAGED_APP/Contents/Helpers/macveyra"
codesign --force --sign "$SIGN_ID" "$STAGED_APP"
codesign --verify --deep --strict "$STAGED_APP"
"$STAGED_APP/Contents/Helpers/DebloatCore" profiles > /dev/null
"$STAGED_APP/Contents/Helpers/macveyra" profiles > /dev/null
rm -rf "$APP"
mv "$STAGED_APP" "$APP"
echo "Pronto: $APP (versão $VERSION, build $BUILD)"
