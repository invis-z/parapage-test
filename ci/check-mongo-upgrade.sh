#!/bin/bash
# Refuse MongoDB downgrades and jumps of more than one major version.
# Usage: check-mongo-upgrade.sh <published image> <target version>
# Set BOOTSTRAP=true when nothing has been published yet.
set -euo pipefail

published=$1
target=$2

if ! manifest=$(docker buildx imagetools inspect --raw "$published" 2>&1); then
  if [ "${BOOTSTRAP:-false}" = true ]; then
    echo "Nothing published yet; accepting MongoDB $target"
    exit 0
  fi
  echo "$manifest"
  echo "::error::Cannot read $published. For the very first build, run the workflow manually with 'bootstrap' ticked."
  exit 1
fi

# Our own annotation. The image's version *label* is Ubuntu's, not MongoDB's.
current=$(jq -r '.annotations["org.opencontainers.image.version"] // empty' <<< "$manifest")
[ -n "$current" ] || { echo "::error::$published has no version annotation"; exit 1; }

cur=${current%%.*}
new=${target%%.*}
if [ "$new" -lt "$cur" ] || [ "$new" -gt $((cur + 1)) ]; then
  echo "::error::Refusing to move MongoDB from $current to $target"
  exit 1
fi
echo "MongoDB $current -> $target is allowed"
