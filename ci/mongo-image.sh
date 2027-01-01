#!/bin/bash
# Print the MongoDB image to use: the one in databases/Dockerfile, unless
# Overleaf's Toolkit has moved on to another release line (8.0 to 9.0, say) for
# the Overleaf release in use. Then it is the newest image of that line.
# Usage: mongo-image.sh <overleaf version>
set -euo pipefail

overleaf=$1
toolkit=${TOOLKIT_URL:-https://raw.githubusercontent.com/overleaf/toolkit/master/lib/config-seed}
pinned=$(sed -n 's/^FROM \(mongo:.*\)/\1/p' "$(dirname "$0")/../databases/Dockerfile")
stay() {
  echo "$1: staying on $pinned" >&2
  echo "$pinned"
  exit 0
}
get() { curl -fsSL --retry 3 "$toolkit/$1"; }

[[ $pinned =~ ^mongo:([0-9]+\.[0-9]+)\. ]] || { echo "::error::No MongoDB version in databases/Dockerfile" >&2; exit 1; }
line=${BASH_REMATCH[1]}

if ! release=$(get version) || ! settings=$(get overleaf.rc); then
  stay "::warning::Cannot read Overleaf's Toolkit"
fi
release=$(tr -d '[:space:]' <<< "$release")
[ "$release" = "$overleaf" ] || stay "The Toolkit is on Overleaf $release, not $overleaf"
wanted=$(sed -n 's/^MONGO_VERSION=//p' <<< "$settings" | tr -d "\"'[:space:]")
[[ $wanted =~ ^[0-9]+\.[0-9]+$ ]] || stay "::warning::Unexpected MONGO_VERSION '$wanted' in Overleaf's Toolkit"
[ "$wanted" != "$line" ] || stay "Overleaf uses MongoDB $wanted"
# MongoDB can only be upgraded one major version at a time, and not downgraded
step=$((${wanted%%.*} - ${line%%.*}))
if [ "$step" -lt 0 ] || [ "$step" -gt 1 ]; then
  echo "::error::Refusing to go from MongoDB $line to $wanted" >&2
  exit 1
fi

digest=$(docker buildx imagetools inspect "docker.io/library/mongo:$wanted" --format '{{.Manifest.Digest}}')
version=$(docker buildx imagetools inspect "docker.io/library/mongo:$wanted" --format '{{json .Image}}' |
  jq -er '.["linux/amd64"].config.Env[] | select(startswith("MONGO_VERSION=")) | split("=")[1]')
echo "Overleaf moved from MongoDB $line to $wanted" >&2
echo "mongo:$version@$digest"
