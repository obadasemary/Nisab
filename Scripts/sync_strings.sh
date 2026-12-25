#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

DERIVED_DATA="${NISAB_DERIVED_DATA:-build/strings}"
INTERMEDIATES="$DERIVED_DATA/Build/Intermediates.noindex"

xcodebuild build -quiet \
  -project Nisab.xcodeproj \
  -scheme Nisab \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$DERIVED_DATA" \
  ARCHS=arm64 CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=

xcodebuild build -quiet \
  -project Nisab.xcodeproj \
  -scheme NisabBridge \
  -configuration Debug \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO

sync_catalog() {
  local catalog="$1"
  shift
  local files=() file source folder
  for folder in "$@"; do
    if [ ! -d "$folder" ]; then
      echo "No build output for $catalog: $folder" >&2
      exit 1
    fi
  done
  while IFS= read -r file; do
    source="$(plutil -extract source raw "$file")"
    if [ -f "$source" ]; then files+=("$file"); fi
  done < <(find "$@" -name '*.stringsdata')
  if [ "${#files[@]}" -eq 0 ]; then
    echo "No extracted strings for $catalog" >&2
    exit 1
  fi
  xcrun xcstringstool sync "$catalog" --stringsdata "${files[@]}"
}

require_shared_table() {
  local folder file source parent tables count index seen found=0
  local shared
  shared="$(cd Shared && pwd -P)"
  for folder in "$@"; do
    if [ ! -d "$folder" ]; then
      echo "No build output to check: $folder" >&2
      exit 1
    fi
    seen=0
    while IFS= read -r file; do
      source="$(plutil -extract source raw "$file")" || { echo "Cannot read $file" >&2; exit 1; }
      [ -f "$source" ] || continue
      parent="$(cd "$(dirname "$source")" && pwd -P)"
      case "$parent/" in "$shared"/*) ;; *) continue ;; esac
      seen=$((seen + 1))
      tables="$(plutil -extract tables raw "$file")" || { echo "Cannot read $file" >&2; exit 1; }
      grep -qx Localizable <<<"$tables" || continue
      count="$(plutil -extract tables.Localizable raw "$file")" || { echo "Cannot read $file" >&2; exit 1; }
      for ((index = 0; index < count; index++)); do
        echo "Shared/${source##*/}: \"$(plutil -extract "tables.Localizable.$index.key" raw "$file")\" must use the Shared table" >&2
        found=1
      done
    done < <(find "$folder" -name '*.stringsdata')
    if [ "$seen" -eq 0 ]; then
      echo "No file from Shared/ was found in $folder, so its texts were not checked" >&2
      exit 1
    fi
  done
  if [ "$found" -ne 0 ]; then exit 1; fi
}

APP="$INTERMEDIATES/Nisab.build/Debug-iphonesimulator/Nisab.build"
WIDGETS="$INTERMEDIATES/Nisab.build/Debug-iphonesimulator/NisabWidgets.build"
CORE="$INTERMEDIATES/NisabCore.build/Debug-iphonesimulator/NisabCore.build"
CORE_MAC="$INTERMEDIATES/NisabCore.build/Debug/NisabCore.build"
BRIDGE="$INTERMEDIATES/Nisab.build/Debug/NisabBridge.build"

require_shared_table "$APP" "$WIDGETS"
sync_catalog Packages/NisabCore/Sources/NisabCore/Localizable.xcstrings "$CORE" "$CORE_MAC"
sync_catalog Nisab/Localizable.xcstrings "$APP"
sync_catalog NisabBridge/Localizable.xcstrings "$BRIDGE"
sync_catalog NisabWidgets/Localizable.xcstrings "$WIDGETS"
sync_catalog Shared/Shared.xcstrings "$APP" "$WIDGETS"
perl -0pi -e 's/\{\n\n\s*\}/{}/g' \
  Packages/NisabCore/Sources/NisabCore/Localizable.xcstrings \
  Nisab/Localizable.xcstrings \
  NisabBridge/Localizable.xcstrings \
  NisabWidgets/Localizable.xcstrings \
  Shared/Shared.xcstrings
