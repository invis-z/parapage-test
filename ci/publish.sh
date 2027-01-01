#!/bin/bash
# Push all immutable tags first, then move the three :latest tags together.
# Inputs come from the "Resolve versions" step of build.yml.
set -euo pipefail

# The first upload creates the package, and GHCR can refuse the next one until
# that has settled.
retry() {
  for wait in 15 30 60; do
    "$@" && return
    echo "Upload failed, trying again in ${wait}s"
    sleep "$wait"
  done
  "$@"
}

mirror() { # <source> <immutable tag> <version>
  retry docker buildx imagetools create --tag "$2" \
    --annotation "index:org.opencontainers.image.source=${GITHUB_SERVER_URL:-}/${GITHUB_REPOSITORY:-}" \
    --annotation "index:org.opencontainers.image.version=$3" "$1"
}

retry docker push -q "$APP"
mirror "$MONGO_SRC" "$MONGO" "$MONGO_VERSION"
mirror "$VALKEY_SRC" "$VALKEY" "$VALKEY_VERSION"

retry docker buildx imagetools create --tag "$MONGO_REPO:latest" "$MONGO"
retry docker buildx imagetools create --tag "$VALKEY_REPO:latest" "$VALKEY"
retry docker buildx imagetools create --tag "$APP_REPO:latest" "$APP"
