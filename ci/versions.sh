#!/bin/bash
# Print what this build consists of, as NAME=value lines:
#   APP, MONGO, VALKEY                the images to publish, with immutable tags
#   APP_REPO, MONGO_REPO, VALKEY_REPO the same without a tag
#   MONGO_SRC, VALKEY_SRC             the official images they are copied from
#   MONGO_VERSION, VALKEY_VERSION
set -euo pipefail
cd "$(dirname "$0")/.."

from() { sed -n "s|^FROM \($1.*\)|\1|p" "$2"; }
overleaf=$(from sharelatex/sharelatex: Dockerfile | sed 's/^[^:]*:\([^@ ]*\).*/\1/')
valkey_image=$(from valkey/valkey: databases/Dockerfile)
[ -n "$overleaf" ] && [ -n "$valkey_image" ]
mongo_image=$(ci/mongo-image.sh "$overleaf")

# The image for amd64 alone, so what is tested is exactly what is copied
amd64() {
  local digest
  digest=$(docker buildx imagetools inspect --raw "docker.io/$1" |
    jq -er '[.manifests[] | select(.platform.os == "linux" and .platform.architecture == "amd64")][0].digest')
  echo "docker.io/${1%%:*}@$digest"
}
# <image>:1.2.3@... gives 1.2.3
number() {
  local tag=${1#*:}
  echo "${tag%%@*}"
}
# The first 12 digits of the fingerprint
short() { cut -d: -f2 <<< "$1" | cut -c1-12; }

mongo_src=$(amd64 "library/$mongo_image")
valkey_src=$(amd64 "$valkey_image")
mongo=$(number "$mongo_image")
valkey=$(number "$valkey_image")
# Same patches and same release: same tag, and no new build
inputs=$(git rev-parse HEAD:patches HEAD:Dockerfile | sha256sum)
repo=ghcr.io/${GITHUB_REPOSITORY_OWNER,,}/parapage

cat << EOF
APP=$repo:$overleaf-${inputs::8}
APP_REPO=$repo
MONGO=$repo-mongo:$mongo-$(short "$mongo_src")
MONGO_REPO=$repo-mongo
MONGO_SRC=$mongo_src
MONGO_VERSION=$mongo
VALKEY=$repo-valkey:$valkey-$(short "$valkey_src")
VALKEY_REPO=$repo-valkey
VALKEY_SRC=$valkey_src
VALKEY_VERSION=$valkey
EOF
