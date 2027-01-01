#!/bin/bash
# Build Overleaf with our patches.
# Usage: build-app.sh <tag>
# BUILD_ARGS: extra arguments for docker build, e.g. behind a proxy.
# The label ties the package to this repository.
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck disable=SC2086 # BUILD_ARGS is a list
docker build --provenance=false ${BUILD_ARGS:-} -t "$1" \
  --label "org.opencontainers.image.source=${GITHUB_SERVER_URL:-}/${GITHUB_REPOSITORY:-}" .
