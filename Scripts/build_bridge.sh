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
APPCAST="$BUILD_DIR/appcast.xml"
export NISAB_PACKAGES="$BUILD_DIR/packages"

rm -rf "$ARCHIVE" "$EXPORT_DIR" "$ZIP" "$DMG" "$APPCAST"
mkdir -p "$BUILD_DIR"

xcodebuild archive \
  -project Nisab.xcodeproj \
  -scheme NisabBridge \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" \
  -clonedSourcePackagesDirPath "$NISAB_PACKAGES" \
  -allowProvisioningUpdates

xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist Scripts/ExportOptionsMac.plist \
  -allowProvisioningUpdates

Scripts/check_bridge_signature.sh "$APP"
TEAM="$(codesign -dvv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
IDENTITY="$(security find-identity -v -p codesigning | grep "Developer ID Application: .*($TEAM)" | head -1 | awk '{print $2}')" || true
if [ -z "$IDENTITY" ]; then
  echo "The login keychain has no Developer ID Application certificate for team $TEAM, which the DMG needs" >&2
  exit 1
fi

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

codesign --force --timestamp --sign "$IDENTITY" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile nisab-notary --wait
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"

echo "$DMG"
if [ -n "$(plutil -extract SUPublicEDKey raw "$APP/Contents/Info.plist")" ]; then
  Scripts/make_appcast.sh "$APP" "$DMG" "$APPCAST"
else
  echo "NISAB_UPDATE_KEY is empty, so this build can't update itself and has no appcast" >&2
fi
