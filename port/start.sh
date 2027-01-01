#!/bin/bash
# Carry patches/ over to another Overleaf release.
# Usage: start.sh <old version> <new version> <work directory>
#
# <work>/new becomes a git repository with the new release and one commit per
# patch. At a conflict, git stops there as usual.
set -euo pipefail
old=$1 new=$2 work=$3
patches=$(cd "$(dirname "$0")/../patches" && pwd)

# The source inside an official image, as a git repository
source_of() { # <version> <directory>
  mkdir -p "$2"
  docker run --rm --entrypoint tar "sharelatex/sharelatex:$1" -C /overleaf \
    --exclude=node_modules --exclude=.cache --exclude=services/web/public \
    -cf - services libraries genScript.js services.js | tar -xf - -C "$2"
  git -C "$2" init -q
  git -C "$2" config user.name "patch port"
  git -C "$2" config user.email "parapage@localhost"
  git -C "$2" add -A -f
  git -C "$2" commit -q -m "Overleaf $1"
  git -C "$2" tag base
}
source_of "$old" "$work/old"
source_of "$new" "$work/new"
git -C "$work/old" am -q --whitespace=nowarn "$patches"/*.patch

cd "$work/new"
git fetch -q ../old HEAD:refs/heads/old-patched refs/tags/base:refs/tags/old-base
if ! git cherry-pick old-base..old-patched; then
  cat << EOF

Solve the conflicts in $PWD, then run there:
  git add -A -f && git cherry-pick --continue
EOF
  exit 1
fi
echo "All patches fit"
