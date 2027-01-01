#!/bin/bash
# Push all immutable tags first, then move the three :latest tags together.
# Inputs come from the "Resolve versions" step of build.yml.
set -euo pipefail

mirror() { # <source> <immutable tag> <version>
  docker buildx imagetools create --tag "$2" \
    --annotation "index:org.opencontainers.image.version=$3" "$1"
}

docker push -q "$APP"
mirror "$MONGO_SRC" "$MONGO" "$MONGO_VERSION"
mirror "$VALKEY_SRC" "$VALKEY" "$VALKEY_VERSION"

docker buildx imagetools create --tag "$MONGO_REPO:latest" "$MONGO"
docker buildx imagetools create --tag "$VALKEY_REPO:latest" "$VALKEY"
docker buildx imagetools create --tag "$APP_REPO:latest" "$APP"
