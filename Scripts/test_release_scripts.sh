#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
unset GITHUB_ACTIONS

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT
mkdir -p "$WORK/bin" "$WORK/repo/Scripts" "$WORK/repo/Nisab.xcodeproj"
cp Scripts/check_release_tag.sh Scripts/github_release.sh "$WORK/repo/Scripts/"

cat > "$WORK/bin/gh" <<'GH'
#!/bin/bash
set -euo pipefail
change() { jq "$@" "$STATE" > "$STATE.new" && mv "$STATE.new" "$STATE"; }
if [[ "$1" == api ]]; then
  [[ "$2 $3" == 'repos/{owner}/{repo}/releases/latest --jq' ]]
  jq -r '.latest as $tag | .releases[$tag]' "$STATE" | jq -r "$4"
  exit
fi
[[ "$1" == release ]]
action="$2" tag="$3"
shift 3
[[ "$action" == create ]] || jq -e --arg tag "$tag" '.releases[$tag]' "$STATE" > /dev/null || { echo "release not found" >&2; exit 1; }
[[ "$action" != view ]] || exit 0
echo "$action $tag" >> "$CALLS"
if [[ "$action" == create ]]; then
  ! jq -e --arg tag "$tag" '.releases[$tag]' "$STATE" > /dev/null
  change --arg tag "$tag" '.releases[$tag] = {tag_name: $tag, prerelease: false, assets: []}'
fi
make_latest=true
while [[ $# -gt 0 ]]; do
  case "$1" in
    --verify-tag) git ls-remote --exit-code origin "refs/tags/$tag" > /dev/null ;;
    --prerelease) change --arg tag "$tag" '.releases[$tag].prerelease = true' ;;
    --prerelease=false) change --arg tag "$tag" '.releases[$tag].prerelease = false' ;;
    --latest=false) make_latest=false ;;
    --title) change --arg tag "$tag" --arg text "$2" '.releases[$tag].name = $text'; shift ;;
    --notes) change --arg tag "$tag" --arg text "$2" '.releases[$tag].body = $text'; shift ;;
    *) echo "unexpected $1" >&2; exit 1 ;;
  esac
  shift
done
if [[ "$make_latest" == true || -n "${IGNORE_LATEST:-}" ]]; then
  change --arg tag "$tag" 'if .releases[$tag].prerelease then . else .latest = $tag end'
fi
GH
chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH" STATE="$WORK/state.json" CALLS="$WORK/calls"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=user@example.com GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=user@example.com

cd "$WORK/repo"
git init -q --bare ../origin.git
git init -q -b main
git remote add origin ../origin.git

failures=0
report() {
  if [[ "$1" == ok ]]; then echo "ok: $2"; else echo "FAILED: $2"; echo "$3"; failures=$((failures + 1)); fi
}
accepts() {
  local output
  if output=$("${@:3}" 2>&1) && [[ "$output" == *"$2"* ]]; then report ok "$1"; else report no "$1" "$output"; fi
}
refuses() {
  local output
  if ! output=$("${@:3}" 2>&1) && [[ "$output" == *"$2"* ]]; then report ok "$1"; else report no "$1" "$output"; fi
}
state() {
  if jq -e "$2" "$STATE" > /dev/null; then report ok "$1"; else report no "$1" "$(jq . "$STATE")"; fi
}
no_calls() {
  if [[ ! -s "$CALLS" ]]; then report ok "$1"; else report no "$1" "$(cat "$CALLS")"; fi
}
commit_build() {
  jq -n --arg version "$1" --argjson build "$2" '{objects: {
    P: {isa: "PBXProject", buildConfigurationList: "PL"}, PL: {buildConfigurations: ["PR"]},
    PR: {name: "Release", buildSettings: {MARKETING_VERSION: $version, CURRENT_PROJECT_VERSION: $build}},
    T: {isa: "PBXNativeTarget", name: "Nisab", buildConfigurationList: "TL"}, TL: {buildConfigurations: ["TR"]},
    TR: {name: "Release", buildSettings: {}}}}' > Nisab.xcodeproj/project.pbxproj
  printf '# Changelog\n\n## %s\n- Text of build %s with `code` and "quotes".\n\n## NisabBridge 9\n- Helper text.\n\n## 0.0.1\n- Old text.\n' \
    "${3:-$1.$2}" "$2" > CHANGELOG.md
  git add -A
  git commit -qm "Build $2"
}
tag() { git tag -a "$1" -m "$1"; }
publish() { git push -q origin --all && git push -q origin --tags && git fetch -q origin; }

commit_build 0.1 10
tag v0.1.10
commit_build 0.1 11
git tag v0.1.11
commit_build 0.1 12
tag v0.1.13
commit_build 0.1 14 0.1.99
tag v0.1.14
commit_build 0.1 15
untagged=$(git rev-parse HEAD)
commit_build 0.1 16
tag v0.1.16

git checkout -q -b release/0.1 v0.1.10
commit_build 0.1 17
tag v0.1.17
commit_build 0.1.1 18
tag v0.1.1.18
commit_build 0.1 19
tag v0.1.20
git checkout -q -b release/from-main "$untagged"
commit_build 0.1 21
tag v0.1.21
git checkout -q -b release/from-lightweight v0.1.11
commit_build 0.1 22
tag v0.1.22
git checkout -q -b fix/other v0.1.10
commit_build 0.1 23
tag v0.1.23
git checkout -q -b release/mixed v0.1.10
git merge -q -s ours --no-edit "$untagged"
commit_build 0.1 24
tag v0.1.24
git checkout -q main
commit_build 0.1 25
tag bridge-v0.1
publish
git checkout -q -b release/not-pushed v0.1.10
commit_build 0.1 26
tag v0.1.26
git checkout -q main

check=Scripts/check_release_tag.sh
accepts "a tag on main" "Nisab 0.1 (10), on main" $check v0.1.10
accepts "a fix on a release branch" "Nisab 0.1 (17), on release/0.1, which starts at v0.1.10" $check v0.1.17
accepts "a second fix with a three-part version" "Nisab 0.1.1 (18), on release/0.1, which starts at v0.1.10" $check v0.1.1.18
refuses "a lightweight tag" "lightweight" $check v0.1.11
refuses "a tag with another build number" "but the Nisab target is 0.1 (12)" $check v0.1.13
refuses "a tag without a changelog section" "no '## 0.1.14' section" $check v0.1.14
refuses "a fix with another build number" "but the Nisab target is 0.1 (19)" $check v0.1.20
refuses "a release branch that starts at an untagged commit" "does not start at an earlier" $check v0.1.21
refuses "a release branch that starts at a lightweight tag" "does not start at an earlier" $check v0.1.22
refuses "a tag on any other branch" "not on main or on a release/* branch" $check v0.1.23
refuses "a release branch with main merged in" "does not start at an earlier" $check v0.1.24
refuses "a release branch that is not pushed" "not on main or on a release/* branch" $check v0.1.26
refuses "a helper tag" "is not a v<version>.<build> tag" $check bridge-v0.1
refuses "a tag that does not exist" "does not exist" $check v0.1.98

reset() {
  rm -f "$CALLS"
  jq -n '{latest: "bridge-v0.1", releases: {"bridge-v0.1": {tag_name: "bridge-v0.1", prerelease: false, assets: [{name: "NisabBridge.dmg"}]}}}' > "$STATE"
}
release=Scripts/github_release.sh

reset
accepts "a dry run prints the pre-release" "--prerelease --latest=false" $release testflight v0.1.10 --dry-run
no_calls "a dry run of the pre-release changes nothing"
accepts "adds a pre-release" "latest release is bridge-v0.1" $release testflight v0.1.10
state "the pre-release has its title, text and mark" '.releases["v0.1.10"] | .prerelease and .name == "Nisab 0.1 (10) – TestFlight"
  and (.body | contains("Text of build 10 with `code` and \"quotes\".") and (contains("Helper") or contains("Old") | not))'
state "the pre-release leaves NisabBridge latest" '.latest == "bridge-v0.1"'
rm -f "$CALLS"
accepts "a dry run prints the App Store release" "--prerelease=false --latest=false" $release app-store v0.1.10 --dry-run
no_calls "a dry run of the App Store release changes nothing"
accepts "turns the pre-release into the App Store release" "latest release is bridge-v0.1" $release app-store v0.1.10
state "the App Store release keeps its text" '.releases["v0.1.10"] | (.prerelease | not) and .name == "Nisab 0.1 (10) – App Store" and (.body | contains("build 10"))'
state "the App Store release leaves NisabBridge latest" '.latest == "bridge-v0.1"'
rm -f "$CALLS"
accepts "a second upload run leaves the App Store release alone" "stays as it is" $release testflight v0.1.10
no_calls "a second upload run changes nothing"

reset
refuses "an App Store release without a pre-release" "has no GitHub release" $release app-store v0.1.10
refuses "a helper tag as an iPhone build" "is not a v<version>.<build> tag" $release app-store bridge-v0.1
refuses "a lightweight tag as a pre-release" "not an annotated tag" $release testflight v0.1.11
refuses "a build without changelog text" "has no text under '## 0.1.14'" $release testflight v0.1.14
refuses "an unknown stage" "Usage" $release nightly v0.1.10
refuses "a wrong option" "Usage" $release testflight v0.1.10 --dryrun
no_calls "a refused command changes nothing"

$release testflight v0.1.10 > /dev/null
rm -f "$CALLS"
jq '.releases["bridge-v0.1"].assets = []' "$STATE" > "$STATE.new" && mv "$STATE.new" "$STATE"
refuses "an App Store release while the helper's download is missing" "must be NisabBridge" $release app-store v0.1.10
no_calls "a missing helper download stops the change"
reset
$release testflight v0.1.10 > /dev/null
IGNORE_LATEST=1 refuses "an iPhone build that became latest" "must be NisabBridge" $release app-store v0.1.10

[[ $failures == 0 ]] || { echo "$failures checks failed" >&2; exit 1; }
echo "All release script checks passed"
