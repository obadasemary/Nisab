#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  echo "${GITHUB_ACTIONS:+::error::}$1" >&2
  exit 1
}

usage="Usage: Scripts/github_release.sh testflight|app-store <tag> [--dry-run]"
[[ $# == 2 || ( $# == 3 && "$3" == --dry-run ) ]] || fail "$usage"
stage="$1"
tag="$2"
dry_run="${3:-}"
[[ "$stage" == testflight || "$stage" == app-store ]] || fail "$usage"
[[ "$tag" =~ ^v[0-9]+(\.[0-9]+){2,3}$ ]] || fail "'$tag' is not a v<version>.<build> tag, like v0.1.9"
ref="refs/tags/$tag"
[[ $(git cat-file -t "$ref" 2> /dev/null) == tag ]] || fail "$tag is not an annotated tag in this clone"
numbers=${tag#v}
name="Nisab ${numbers%.*} (${numbers##*.})"

change() {
  if [[ -n "$dry_run" ]]; then
    printf 'Would run:'
    printf ' %q' "$@"
    echo
  else
    "$@"
  fi
}

require_helper_latest() {
  local latest
  latest=$(gh api 'repos/{owner}/{repo}/releases/latest' \
    --jq 'select(any(.assets[]; .name == "NisabBridge.dmg")) | .tag_name') || fail "Cannot read the latest release"
  [[ "$latest" == bridge-v* ]] \
    || fail "The latest release must be NisabBridge, or its download link breaks. Run: gh release edit bridge-v<version> --latest"
  echo "The latest release is $latest"
}

case "$stage" in
  testflight)
    if gh release view "$tag" --json tagName > /dev/null 2>&1; then
      echo "$tag already has a GitHub release, which stays as it is"
    else
      changelog=$(git show "$ref:CHANGELOG.md") || fail "$tag has no CHANGELOG.md"
      notes=$(awk -v heading="## $numbers" '/^## / { inside = $0 == heading; next } inside' <<< "$changelog")
      [[ "$notes" =~ [^[:space:]] ]] || fail "CHANGELOG.md has no text under '## $numbers' at $tag"
      change gh release create "$tag" --verify-tag --prerelease --latest=false --title "$name – TestFlight" --notes "$notes"
    fi
    ;;
  app-store)
    gh release view "$tag" --json tagName > /dev/null || fail "$tag has no GitHub release. Add its TestFlight pre-release first"
    require_helper_latest
    change gh release edit "$tag" --prerelease=false --latest=false --title "$name – App Store"
    ;;
esac
require_helper_latest
