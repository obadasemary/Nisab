#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  echo "${GITHUB_ACTIONS:+::error::}$1" >&2
  exit 1
}

tag="${1:-}"
[[ "$tag" =~ ^v[0-9]+(\.[0-9]+){2,3}$ ]] || fail "'$tag' is not a v<version>.<build> tag, like v0.1.9"
ref="refs/tags/$tag"
git rev-parse --quiet --verify "$ref" > /dev/null || fail "$tag does not exist"
[[ $(git cat-file -t "$ref") == tag ]] || fail "$tag is a lightweight tag; recreate it with 'git tag -a'"

main=refs/remotes/origin/main
if git merge-base --is-ancestor "$ref^{commit}" "$main"; then
  place=main
else
  place=$(git for-each-ref --count=1 --contains "$ref^{commit}" --format='%(refname:lstrip=3)' refs/remotes/origin/release/)
  [[ -n "$place" ]] || fail "$tag is not on main or on a release/* branch"
  start=$(git merge-base "$ref^{commit}" "$main") || fail "$place shares no history with main"
  base=$(git for-each-ref --points-at "$start" --format='%(objecttype) %(refname:lstrip=2)' refs/tags/ \
    | sed -nE 's/^tag (v[0-9]+(\.[0-9]+){2,3})$/\1/p' | head -n 1)
  [[ -n "$base" ]] || fail "$place does not start at an earlier v<version>.<build> tag"
  place="$place, which starts at $base"
fi

numbers=${tag#v}
version=${numbers%.*}
build=${numbers##*.}
project=$(git show "$ref:Nisab.xcodeproj/project.pbxproj" | plutil -convert json -o - - | jq -er '
  .objects as $o
  | def release($list): $o[$list].buildConfigurations | map($o[.]) | map(select(.name == "Release"))[0].buildSettings;
  ($o[] | select(.isa == "PBXProject") | release(.buildConfigurationList))
  + ($o[] | select(.isa == "PBXNativeTarget" and .name == "Nisab") | release(.buildConfigurationList))
  | "\(.MARKETING_VERSION) (\(.CURRENT_PROJECT_VERSION))"
') || fail "cannot read the Nisab target's version at $tag"
[[ "$project" == "$version ($build)" ]] || fail "$tag means $version ($build), but the Nisab target is $project"

changelog=$(git show "$ref:CHANGELOG.md") || fail "$tag has no CHANGELOG.md"
grep -qxF "## $numbers" <<< "$changelog" || fail "CHANGELOG.md has no '## $numbers' section at $tag"

echo "$tag is ready to archive: Nisab $project, on $place"
