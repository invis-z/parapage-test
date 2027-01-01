#!/bin/bash
# Carry patches/ over to another Overleaf release.
# Usage: port-start.sh <old version> <new version> <work directory>
#
# <work>/old and <work>/new get the two releases with one commit per patch.
# What could not be placed is listed in <work>/unplaced.txt.
set -euo pipefail
old=$1 new=$2 work=$3
here=$(cd "$(dirname "$0")" && pwd)

mkdir -p "$work"
work=$(cd "$work" && pwd)
"$here/extract-source.sh" "$old" "$work/old"
"$here/extract-source.sh" "$new" "$work/new"
git -C "$work/old" am -q --whitespace=nowarn "$here"/../patches/*.patch
git -C "$work/new" fetch -q "$work/old" "HEAD:refs/heads/old-patched" "refs/tags/base:refs/tags/old-base"

: > "$work/unplaced.txt"
mkdir "$work/rejected"
cd "$work/new"
for commit in $(git rev-list --reverse old-base..old-patched); do
  name=$(git log -1 --format=%s "$commit")
  git format-patch -1 --stdout "$commit" > "$work/current.patch"
  if git apply --index --whitespace=nowarn "$work/current.patch" 2> /dev/null; then
    echo "[applies] $name"
  else
    git apply --reject --whitespace=nowarn "$work/current.patch" > "$work/apply.log" 2>&1 || true
    grep "already exists" "$work/apply.log" >> "$work/unplaced.txt" || true
    if "$here/place_hunks.py" .; then
      echo "[re-placed] $name"
    else
      echo "[NOT placed] $name"
      # Out of the way, so the next patch does not see them
      find . -name '*.rej' -not -path './.git/*' -exec cp --parents {} "$work/rejected/" \; -delete
    fi
  fi
  git add -A -f
  git commit -q --allow-empty -C "$commit"
done
cp -a "$work/rejected/." .
find . -name '*.rej' -not -path './.git/*' >> "$work/unplaced.txt"
