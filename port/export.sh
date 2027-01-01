#!/bin/bash
# Write the ported patches to a new directory and report whether their edits
# are the same as before. Exits 0 if they are, 3 if they differ.
# Usage: export.sh <work directory> <output directory>
set -euo pipefail
work=$(cd "$1" && pwd)
out=$(realpath -m "$2")
here=$(cd "$(dirname "$0")" && pwd)
cd "$work/new"

mapfile -d '' changed < <(git diff --name-only -z base)
if grep -ls '^<<<<<<< ' "${changed[@]}" || [ -e .git/CHERRY_PICK_HEAD ]; then
  echo "Some conflicts are still not solved" >&2
  exit 1
fi
mkdir "$out"

# Give later changes to the last patch that touches the same file
git add -A -f
mapfile -d '' changed < <(git diff --cached --name-only -z)
git reset -q
extra=()
for f in "${changed[@]}"; do
  owner=$(git log -1 --format=%H base..HEAD -- "$f")
  if [ -n "$owner" ]; then
    git add -A -f -- "$f"
    git commit -q --fixup "$owner"
  else
    extra+=("$f")
  fi
done
if [ "${#extra[@]}" -gt 0 ]; then
  git add -A -f -- "${extra[@]}"
  git commit -q -m "Port fixes outside the original patches"
fi
GIT_SEQUENCE_EDITOR=: git rebase -q -i --autosquash base

# Same file names as today; an extra commit becomes 99-port-fixes.patch
names=("$here"/../patches/*.patch)
i=0
for commit in $(git rev-list --reverse base..HEAD); do
  name=99-port-fixes.patch
  if [ "$i" -lt "${#names[@]}" ]; then name=${names[$i]##*/}; fi
  git format-patch -1 --stdout --no-signature "$commit" > "$out/$name"
  i=$((i + 1))
done

# Compare only the added and removed lines of each file
edits() { git diff -U0 "$1" "$2" | grep -vE '^(@@|index )'; }
if diff -U2 <(edits old-base old-patched) <(edits base HEAD) > "$work/edits.diff"; then
  echo "Edits are identical"
else
  echo "Edits differ"
  exit 3
fi
