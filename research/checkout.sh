#!/usr/bin/env bash
set -euo pipefail
# The original draft contains a gitlink without a .gitmodules entry.
[[ $1 =~ ^[a-f0-9]{40}$ ]]
git init -q target
rev=$1
if [[ $1 == $(jq -r .combined.sha research/revisions.json) ]]; then rev=$(jq -r .opt.sha research/revisions.json); fi
git -C target fetch -q --no-tags --depth=1 "https://github.com/$GITHUB_REPOSITORY.git" "$rev"
git -C target checkout -q --detach FETCH_HEAD
test "$(git -C target rev-parse HEAD)" = "$rev"
if [[ $rev != "$1" ]]; then
  git -C target apply --index ../research/combined.patch
  test "$(git -C target write-tree)" = "$1"
fi
echo "$1" > target/.git/lab-revision
