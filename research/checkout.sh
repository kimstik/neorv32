#!/usr/bin/env bash
set -euo pipefail
# The original draft contains a gitlink without a .gitmodules entry.
[[ $1 =~ ^[a-f0-9]{40}$ ]]
git init -q target
git -C target fetch -q --no-tags --depth=1 "https://github.com/$GITHUB_REPOSITORY.git" "$1"
git -C target checkout -q --detach FETCH_HEAD
test "$(git -C target rev-parse HEAD)" = "$1"
