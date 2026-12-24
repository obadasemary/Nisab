#!/bin/bash
# One-time setup, before the first run:
#   xcrun notarytool store-credentials nisab-notary --apple-id <apple-id> --team-id <team-id> --password <app-specific-password>
set -euo pipefail

cd "$(dirname "$0")/.."

BUILD_DIR=build
ARCHIVE="$BUILD_DIR/NisabBridge.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
APP="$EXPORT_DIR/NisabBridge.app"
ZIP="$BUILD_DIR/NisabBridge.zip"
DMG="$BUILD_DIR/NisabBridge.dmg"

rm -rf "$ARCHIVE" "$EXPORT_DIR" "$ZIP" "$DMG"
mkdir -p "$BUILD_DIR"

xcodebuild archive \
  -project Nisab.xcodeproj \
  -scheme NisabBridge \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates

xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist Scripts/ExportOptionsMac.plist \
  -allowProvisioningUpdates

ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile nisab-notary --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"

STAGING_DIR="$(mktemp -d "$BUILD_DIR/NisabBridge.dmg.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
trap 'exit 130' INT TERM
ditto "$APP" "$STAGING_DIR/NisabBridge.app"
ln -s /Applications "$STAGING_DIR/Applications"
hdiutil create -volname NisabBridge -srcfolder "$STAGING_DIR" -ov -format UDZO "$DMG"
rm -f "$ZIP"

echo "$DMG"
