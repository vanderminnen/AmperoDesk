#!/bin/bash
# Build Ampero Desk and pack it into a disk image (.dmg) with an Applications link.
# Open the .dmg, then drag "Ampero Desk" onto "Applications".
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
./Scripts/build-app.sh "$CONFIG"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
APP="dist/AmperoDesk.app"
DMG="dist/AmperoDesk-$VERSION.dmg"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Ampero Desk"
cp -R "$APP" "$STAGE/Ampero Desk/Ampero Desk.app"
ln -s /Applications "$STAGE/Ampero Desk/Applications"

cat > "$STAGE/Ampero Desk/Read Me.txt" <<'TXT'
Ampero Desk — install

1. Drag "Ampero Desk.app" onto "Applications".
2. Open Applications and start "Ampero Desk".

If macOS blocks the app: open System Settings > Privacy & Security
and press "Open Anyway". This is needed only when the app is signed
on one Mac and copied to another.
TXT

rm -f "$DMG"
hdiutil create -volname "Ampero Desk" -srcfolder "$STAGE/Ampero Desk" \
  -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
echo "Built $DMG ($(du -h "$DMG" | cut -f1))"
echo "Open it with: open $DMG"
