#!/bin/bash
# Makes the signed appcast for a NisabBridge DMG: Scripts/make_appcast.sh <NisabBridge.app> <NisabBridge.dmg> <appcast.xml>
# The private key is read from the login keychain, or from the file in NISAB_UPDATE_KEY_FILE.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  echo "$1" >&2
  exit 1
}

APP="$1"
DMG="$2"
OUTPUT="$3"
BIN="${NISAB_PACKAGES:-build/packages}/artifacts/sparkle/Sparkle/bin"
KEY=(--account nisab-bridge)
if [ -n "${NISAB_UPDATE_KEY_FILE:-}" ]; then KEY=(--ed-key-file "$NISAB_UPDATE_KEY_FILE"); fi

info() { plutil -extract "$1" raw "$APP/Contents/Info.plist"; }
VERSION="$(info CFBundleShortVersionString)"
BUILD="$(info CFBundleVersion)"
ID="$(info CFBundleIdentifier)"
MINIMUM="$(info LSMinimumSystemVersion)"
FEED="$(info SUFeedURL)"
PREFIX="${NISAB_DOWNLOAD_PREFIX:-}"
if [ -z "$PREFIX" ]; then
  [ "$ID" = com.SamuraiStudios.NisabBridge ] || fail "Set NISAB_DOWNLOAD_PREFIX to the address of the folder that will hold your DMG"
  PREFIX="https://github.com/obadasemary/Nisab/releases/download/bridge-v$VERSION/"
fi
[[ "$PREFIX" == */ ]] || fail "NISAB_DOWNLOAD_PREFIX must end in /"

STATUS="$(curl -sSL -o "$OUTPUT.published" -w '%{http_code}' "$FEED")" || fail "Could not read the published appcast at $FEED"
case "$STATUS" in
  200)
    PUBLISHED="$(xmllint --xpath 'string(//*[local-name()="item"][1]/*[local-name()="version"])' "$OUTPUT.published")"
    [[ "$PUBLISHED" =~ ^[0-9]+$ ]] || fail "Could not read the build number in the published appcast"
    [ "$BUILD" -gt "$PUBLISHED" ] || fail "Build $BUILD must be higher than the published build $PUBLISHED, or no Mac will be offered it"
    ;;
  404) echo "No appcast is published yet" ;;
  *) fail "The published appcast answered HTTP $STATUS" ;;
esac
rm -f "${OUTPUT:?}.published"

FOLDER="$(mktemp -d)"
trap 'rm -rf "${FOLDER:?}"' EXIT
cp "$DMG" "$FOLDER/NisabBridge.dmg"
"$BIN/generate_appcast" "${KEY[@]}" --maximum-deltas 0 \
  --download-url-prefix "$PREFIX" "$FOLDER"

FEED_FILE="$FOLDER/appcast.xml"
value() { xmllint --xpath "string(//*[local-name()='$1'])" "$FEED_FILE"; }
[ "$(value version)" = "$BUILD" ] || fail "The appcast has the wrong build"
[ "$(value minimumSystemVersion)" = "$MINIMUM" ] || fail "The appcast must say that it needs macOS $MINIMUM"
[ "$(value bundleIdentifier)" = "$ID" ] || fail "The appcast must name $ID"
[ -n "$(xmllint --xpath 'string(//enclosure/@*[local-name()="edSignature"])' "$FEED_FILE")" ] || fail "The DMG is not signed in the appcast"
"$BIN/sign_update" "${KEY[@]}" --verify "$FEED_FILE" || fail "The appcast's signature is not valid"
cp "$FEED_FILE" "$OUTPUT"
echo "$OUTPUT"
