#!/bin/bash
# Put the source inside an official Overleaf image into a new git repository.
# Usage: extract-source.sh <version> <directory>
set -euo pipefail
version=$1 dir=$2

mkdir -p "$dir"
docker run --rm --entrypoint tar "sharelatex/sharelatex:$version" -C /overleaf \
  --exclude=node_modules --exclude=.cache --exclude=services/web/public \
  -cf - services libraries genScript.js services.js | tar -xf - -C "$dir"
git -C "$dir" init -q
git -C "$dir" config user.name "patch port"
git -C "$dir" config user.email "parapage@localhost"
git -C "$dir" add -A -f
git -C "$dir" commit -q -m "Overleaf $version"
git -C "$dir" tag base
