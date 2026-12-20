#!/usr/bin/env bash
# Creates dist/skos.dmg containing the app and an Applications shortcut.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="dist/skos.app"
[ -d "$APP" ] || { echo "Run scripts/build_app.sh first."; exit 1; }
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "dist/skos.dmg"
hdiutil create -volname "skos" -srcfolder "$STAGE" -ov -format UDZO "dist/skos.dmg"
rm -rf "$STAGE"
echo "Built: dist/skos.dmg"
