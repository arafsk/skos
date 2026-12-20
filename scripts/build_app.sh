#!/usr/bin/env bash
# Builds "dist/skos.app" and signs it (ad-hoc) with the virtualization entitlement.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="dist/skos.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/skos"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/skos"
cp packaging/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature ("-"). Replace with a Developer ID identity for distribution.
codesign --force --sign - --entitlements packaging/Entitlements.plist "$APP"
codesign --verify --verbose=2 "$APP"
echo "Built: $APP"
