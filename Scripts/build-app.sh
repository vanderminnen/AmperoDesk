#!/bin/bash
# Build Ampero Desk for this Mac (Intel x86_64 or Apple silicon) and wrap it as a .app.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
echo "Building Ampero Desk ($CONFIG) for $(uname -m)…"
swift build -c "$CONFIG"

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
APP="dist/AmperoDesk.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/AmperoDesk" "$APP/Contents/MacOS/AmperoDesk"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
if [ -f Resources/UserManual.pdf ]; then
  cp Resources/UserManual.pdf "$APP/Contents/Resources/UserManual.pdf"
else
  echo "Warning: Resources/UserManual.pdf is missing; the app will not have the user manual." >&2
fi
# Sign with the local "AmperoDesk Local Signing" certificate when this Mac has it.
# macOS keeps the Bluetooth permission tied to the signing certificate, so the
# app keeps its permission across builds. Without the certificate, sign ad hoc;
# then macOS asks for Bluetooth again after each build.
IDENTITY="${AMPERODESK_SIGN_ID:-AmperoDesk Local Signing}"
if security find-identity -v -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
  codesign --force --deep --sign "$IDENTITY" "$APP" >/dev/null
  echo "Signed with: $IDENTITY"
else
  codesign --force --deep --sign - "$APP" >/dev/null
  echo "Signed ad hoc (no '$IDENTITY' certificate in the keychain)."
fi
echo "Built $APP"
echo "Open it with: open $APP"
