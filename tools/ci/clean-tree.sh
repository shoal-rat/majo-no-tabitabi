#!/bin/bash
# Fail when the checkout has changed: tracked files modified or new files that are not gitignored.
#   tools/ci/clean-tree.sh "<when>"
cd "$(dirname "$0")/../.." || exit 1
dirty=$(git status --porcelain --untracked-files=all)
if [ -n "$dirty" ]; then
  echo "::error::the tree is not clean $1:"
  echo "$dirty"
  git --no-pager diff --stat
  git --no-pager diff | head -80
  exit 1
fi
echo "tree clean $1"
