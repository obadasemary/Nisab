#!/bin/bash
# Checks which updates Sparkle accepts with the settings in NisabBridge/Info.plist.
# Uses a small stand-in app, a local server and throwaway keys. It never opens the keychain.
set -euo pipefail
cd "$(dirname "$0")/.."

PACKAGES="${NISAB_PACKAGES:-build/packages}"
SPARKLE="$PACKAGES/artifacts/sparkle/Sparkle"
if [ ! -d "$SPARKLE" ]; then
  xcodebuild -resolvePackageDependencies -project Nisab.xcodeproj -scheme NisabBridge -clonedSourcePackagesDirPath "$PACKAGES" > /dev/null
fi
FRAMEWORKS="$SPARKLE/Sparkle.xcframework/macos-arm64_x86_64"
ID=com.example.NisabUpdateTest
WORK="$(mktemp -d)"
SERVER=
# shellcheck disable=SC2329
cleanup() {
  if [ -n "$SERVER" ]; then kill "$SERVER" 2> /dev/null || true; fi
  defaults delete "$ID" > /dev/null 2>&1 || true
  rm -rf "${WORK:?}" "${HOME:?}/Library/Caches/com.example.NisabUpdateTest"
}
trap cleanup EXIT
mkdir -p "$WORK/served"

TOOL="$WORK/UpdateTest.app"
mkdir -p "$TOOL/Contents/MacOS" "$TOOL/Contents/Frameworks"
ditto "$FRAMEWORKS/Sparkle.framework" "$TOOL/Contents/Frameworks/Sparkle.framework"
plutil -create xml1 "$TOOL/Contents/Info.plist"
plutil -insert CFBundleIdentifier -string "$ID.tool" "$TOOL/Contents/Info.plist"
plutil -insert CFBundleExecutable -string UpdateTest "$TOOL/Contents/Info.plist"
plutil -insert CFBundleShortVersionString -string 1 "$TOOL/Contents/Info.plist"
plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$TOOL/Contents/Info.plist"
xcrun swiftc -swift-version 5 -F "$FRAMEWORKS" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  Scripts/update_test/main.swift -o "$TOOL/Contents/MacOS/UpdateTest"
codesign --force --sign - "$TOOL" 2> /dev/null
RUN="$TOOL/Contents/MacOS/UpdateTest"

PUBLIC_KEY="$("$RUN" keygen "$WORK/key")"
"$RUN" keygen "$WORK/other-key" > /dev/null
python3 Scripts/update_test/server.py "$WORK/served" "$WORK/requests" "$WORK/port" &
SERVER=$!
disown "$SERVER"
for _ in $(seq 50); do if [ -s "$WORK/port" ]; then break; fi; sleep 0.1; done
URL="http://127.0.0.1:$(cat "$WORK/port")"

echo 'print("stand-in")' > "$WORK/standin.swift"
xcrun swiftc "$WORK/standin.swift" -o "$WORK/standin"
make_app() {
  local app="$1" build="$2" id="$3" info="$1/Contents/Info.plist"
  mkdir -p "$app/Contents/MacOS"
  cp "$WORK/standin" "$app/Contents/MacOS/StandIn"
  plutil -convert json -o - NisabBridge/Info.plist | jq --arg feed "$URL/appcast.xml" --arg key "$PUBLIC_KEY" --arg id "$id" --arg build "$build" '
    with_entries(select(.key | startswith("SU"))) + {
      SUFeedURL: $feed, SUPublicEDKey: $key, CFBundleIdentifier: $id, CFBundleVersion: $build,
      CFBundleShortVersionString: "0.\($build)", CFBundleName: "StandIn", CFBundleExecutable: "StandIn",
      CFBundlePackageType: "APPL", LSMinimumSystemVersion: "15.0", LSUIElement: true
    }' > "$WORK/info.json"
  plutil -convert xml1 -o "$info" "$WORK/info.json"
  codesign --force --sign - "$app" 2> /dev/null
}
make_feed() {
  local folder="$1" key="$2" app="$3"
  mkdir -p "$folder"
  hdiutil create -quiet -volname StandIn -srcfolder "$app" -format UDZO "$folder/StandIn.dmg"
  "$SPARKLE/bin/generate_appcast" --ed-key-file "$key" --download-url-prefix "$URL/" "$folder" > "$WORK/appcast.log" 2>&1 \
    || { cat "$WORK/appcast.log" >&2; exit 1; }
}

make_app "$WORK/old/StandIn.app" 5 "$ID"
make_app "$WORK/new/StandIn.app" 6 "$ID"
make_app "$WORK/newest/StandIn.app" 7 "$ID"
make_app "$WORK/other/StandIn.app" 6 "$ID.other"
make_feed "$WORK/good" "$WORK/key" "$WORK/new/StandIn.app"
make_feed "$WORK/wrong-key" "$WORK/other-key" "$WORK/new/StandIn.app"
make_feed "$WORK/other-app" "$WORK/key" "$WORK/other/StandIn.app"
for name in dmg-from-other-key changed-dmg changed-feed newer-macos; do cp -R "$WORK/good" "$WORK/$name"; done

cp "$WORK/wrong-key/StandIn.dmg" "$WORK/dmg-from-other-key/StandIn.dmg"
python3 - "$WORK/changed-dmg/StandIn.dmg" <<'P'
import sys
with open(sys.argv[1], "r+b") as file:
    file.seek(2000)
    byte = file.read(1)[0]
    file.seek(2000)
    file.write(bytes([byte ^ 1]))
P
sed -i '' 's/0\.6</0.7</' "$WORK/changed-feed/appcast.xml"
if cmp -s "$WORK/good/appcast.xml" "$WORK/changed-feed/appcast.xml"; then echo "The appcast was not changed" >&2; exit 1; fi
sed -i '' 's/minimumSystemVersion>15.0</minimumSystemVersion>99.0</' "$WORK/newer-macos/appcast.xml"
if cmp -s "$WORK/good/appcast.xml" "$WORK/newer-macos/appcast.xml"; then echo "The appcast has no minimum macOS version" >&2; exit 1; fi
"$SPARKLE/bin/sign_update" --ed-key-file "$WORK/key" "$WORK/newer-macos/appcast.xml" > /dev/null

failed=0
count=0
check() {
  local name="$1" expected="$2" version="$3" from="${4:-old}" result installed app
  count=$((count + 1))
  app="$WORK/run-$count/StandIn.app"
  mkdir -p "$WORK/run-$count"
  ditto "$WORK/$from/StandIn.app" "$app"
  rm -f "${WORK:?}/served/appcast.xml" "${WORK:?}/served/StandIn.dmg"
  if [ -d "$WORK/$name" ]; then cp "$WORK/$name/appcast.xml" "$WORK/$name/StandIn.dmg" "$WORK/served/"; fi
  defaults delete "$ID" > /dev/null 2>&1 || true
  for _ in $(seq 20); do
    result="$("$RUN" "$app" 2> "$WORK/stderr")"
    if [ "$result" != error:1004 ]; then break; fi
    echo "        $name: the previous installer is still closing"
    sleep 1
  done
  installed="$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")"
  if [[ "$result" =~ ^$expected$ && "$installed" == "$version" ]]; then
    echo "ok      $name: $result, installed build $installed"
  else
    echo "FAILED  $name: $result, installed build $installed (expected $expected, build $version)"
    cat "$WORK/stderr"
    failed=1
  fi
}

check wrong-key '(found:6 )?error:.*' 5
check dmg-from-other-key 'found:6 error:.*' 5
check changed-dmg 'found:6 error:.*' 5
check changed-feed '(found:6 )?error:.*' 5
check other-app '(found:6 )?error:.*' 5
check newer-macos 'none:3' 5
check missing-feed 'error:.*' 5
check good 'none:[12]' 7 newest
check good 'found:6.*' 6
kill "$SERVER"
check offline 'error:.*NSURLErrorDomain/.*' 5

requests=$(wc -l < "$WORK/requests")
if grep -q "'Cookie'" "$WORK/requests"; then
  echo "FAILED  cookies: a request sent one"
  failed=1
else
  echo "ok      cookies: none in $((requests)) requests"
fi
echo "        last request: $(tail -1 "$WORK/requests")"
exit "$failed"
