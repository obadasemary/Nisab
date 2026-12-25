#!/bin/bash
# Checks that every program inside NisabBridge.app is signed for release: Scripts/check_bridge_signature.sh <NisabBridge.app>
set -euo pipefail

fail() {
  echo "$1" >&2
  exit 1
}

APP="$1"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
details() { codesign -dvv "$1" 2>&1; }
team() { sed -n 's/^TeamIdentifier=//p' <<< "$(details "$1")"; }
entitlements() { codesign -d --entitlements - --xml "$1" 2> /dev/null; }

codesign --verify --deep --strict "$APP" || fail "$APP has an invalid signature"
TEAM="$(team "$APP")"
[[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || fail "$APP has no team"

for part in "$APP" "$APP/Contents/Frameworks/NisabCore.framework" "$SPARKLE" "$SPARKLE/Autoupdate" "$SPARKLE/Updater.app" \
  "$SPARKLE/XPCServices/Installer.xpc" "$SPARKLE/XPCServices/Downloader.xpc"; do
  [ -e "$part" ] || fail "$part is missing"
  text="$(details "$part")"
  [ "$(team "$part")" = "$TEAM" ] || fail "$part is not signed by team $TEAM"
  grep -q '^Authority=Developer ID Application' <<< "$text" || fail "$part is not signed with a Developer ID"
  grep -q 'flags=0x[0-9a-f]*(.*runtime' <<< "$text" || fail "$part has no hardened runtime"
  if grep -q get-task-allow <<< "$(entitlements "$part")"; then fail "$part can be debugged"; fi
done

RIGHTS="$(entitlements "$APP" | plutil -convert json -o - -)"
KEYS="$(jq -r 'keys | join(" ")' <<< "$RIGHTS")"
EXPECTED="com.apple.application-identifier com.apple.developer.icloud-container-environment com.apple.developer.icloud-container-identifiers com.apple.developer.icloud-services com.apple.developer.team-identifier"
[ "$KEYS" = "$EXPECTED" ] || fail "The app's entitlements changed: $KEYS"
CONTAINER="${NISAB_CONTAINER:-iCloud.com.SamuraiStudios.Nisab}"
ENVIRONMENT="$(jq -r '.["com.apple.developer.icloud-container-environment"]' <<< "$RIGHTS")"
[ "$ENVIRONMENT" = Production ] || fail "The app uses the $ENVIRONMENT iCloud environment instead of Production"
CONTAINERS="$(jq -r '.["com.apple.developer.icloud-container-identifiers"] | join(" ")' <<< "$RIGHTS")"
[ "$CONTAINERS" = "$CONTAINER" ] || fail "The app uses the iCloud container $CONTAINERS instead of $CONTAINER"
echo "Signed by $TEAM: the app and every program inside it"
