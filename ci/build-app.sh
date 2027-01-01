#!/bin/bash
# Build Overleaf with our patches.
# Usage: build-app.sh <tag>
# BUILD_ARGS: extra arguments for docker build, e.g. behind a proxy.
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck disable=SC2086 # BUILD_ARGS is a list
docker build --provenance=false ${BUILD_ARGS:-} -t "$1" .

# Podman needs CLSI's seccomp profile as a file on the host, see ol-app.container
docker run --rm --entrypoint cat "$1" /overleaf/services/clsi/seccomp/clsi-profile.json |
  cmp - flatcar/clsi-seccomp.json
