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

fail() {
  echo "$1" >&2
  exit 1
}

SETTINGS="$(xcodebuild -showBuildSettings -project Nisab.xcodeproj -scheme NisabBridge -configuration Release \
  -destination 'generic/platform=macOS' -clonedSourcePackagesDirPath "$NISAB_PACKAGES" -json |
  jq '.[] | select(.target == "NisabBridge") | .buildSettings')"
setting() { jq -r --arg name "$1" '.[$name] // ""' <<< "$SETTINGS"; }
ID="$(setting PRODUCT_BUNDLE_IDENTIFIER)"
NISAB_CONTAINER="$(setting NISAB_ICLOUD_CONTAINER)"
export NISAB_CONTAINER
[ -n "$ID" ] && [ -n "$NISAB_CONTAINER" ] || fail "Could not read the build settings"
UPDATE_KEY="$(setting NISAB_UPDATE_KEY)"
FEED="$(setting NISAB_UPDATE_FEED)"
UPDATES_ITSELF=yes
if [ "$ID" = com.SamuraiStudios.NisabBridge ]; then
  [ -n "$UPDATE_KEY" ] || fail "NISAB_UPDATE_KEY is empty, so this release could never update itself"
  [ -n "$FEED" ] || fail "NISAB_UPDATE_FEED is empty, so this release could never update itself"
elif [ -z "$UPDATE_KEY" ] || [ -z "$FEED" ] || [ "$FEED" = https://raw.githubusercontent.com/obadasemary/Nisab/updates/appcast.xml ]; then
  UPDATES_ITSELF=no
elif [ -z "${NISAB_DOWNLOAD_PREFIX:-}" ]; then
  fail "Set NISAB_DOWNLOAD_PREFIX to the address of the folder that will hold your DMG"
fi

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
  fail "The login keychain has no Developer ID Application certificate for team $TEAM, which the DMG needs"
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
if [ "$UPDATES_ITSELF" = yes ]; then
  Scripts/make_appcast.sh "$APP" "$DMG" "$APPCAST"
else
  echo "This build has no update feed and key of its own, so it can't update itself and has no appcast" >&2
fi
