#!/bin/zsh
# Builds dist/Shotbox.app, signs it, and wraps it in dist/Shotbox.dmg (drag to Applications).
# Free: signs with your "Apple Development" certificate if present (keeps macOS folder access
# across updates), otherwise ad-hoc. Not notarised.
# Usage: scripts/make-dmg.sh            override the identity with SIGN_ID="..." scripts/make-dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build-app.sh
app=dist/Shotbox.app
id="${SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application|Apple Development/ {print $2; exit}')}"
if [[ -n "$id" ]]; then
  codesign --force --timestamp=none --sign "$id" "$app"
else
  id="-"; codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
echo "Signed with: $id"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
rm -f dist/Shotbox.dmg
hdiutil create -volname Shotbox -srcfolder "$stage" -fs HFS+ -format UDZO -ov dist/Shotbox.dmg >/dev/null
[[ "$id" != "-" ]] && codesign --force --timestamp=none --sign "$id" dist/Shotbox.dmg
hdiutil verify dist/Shotbox.dmg >/dev/null
echo "Built dist/Shotbox.dmg"
