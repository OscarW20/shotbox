#!/bin/zsh
# Builds dist/Shotbox.app (release, ad-hoc signed). Open at login needs the .app, not `swift run`.
# Usage: scripts/build-app.sh [--install]   (--install copies it to ~/Applications)
set -euo pipefail
cd "$(dirname "$0")/.."
extra=()
[[ -n "${SANDBOX_BUILD:-}" ]] && extra=(--disable-sandbox)
swift build -c release --product Shotbox "${extra[@]}"
bin="$(swift build -c release --show-bin-path "${extra[@]}")/Shotbox"
app=dist/Shotbox.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/Shotbox"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.oscarw.shotbox</string>
  <key>CFBundleName</key><string>Shotbox</string>
  <key>CFBundleDisplayName</key><string>Shotbox</string>
  <key>CFBundleExecutable</key><string>Shotbox</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSDesktopFolderUsageDescription</key><string>Shotbox shows your recent screenshots, which macOS saves to this folder.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Shotbox shows your recent screenshots, which are saved to this folder.</string>
  <key>NSHumanReadableCopyright</key><string>Everything stays on your Mac.</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"
if [[ "${1:-}" == "--install" ]]; then
  mkdir -p ~/Applications
  rm -rf ~/Applications/Shotbox.app
  cp -R "$app" ~/Applications/
  echo "Installed ~/Applications/Shotbox.app"
fi
