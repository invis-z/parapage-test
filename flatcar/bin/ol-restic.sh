#!/bin/bash
# Run restic in a container; Flatcar does not ship it.
# Usage: ol-restic.sh snapshots
set -euo pipefail

image=docker.io/restic/restic:0.20.0@sha256:c907f4b76cf63e41517573a37b0319ff78b83db524aac3401a1cf54521d8f2a4
root=${OL_ROOT:-/var/lib/ol}
mkdir -p "$root/staging" "$root/restore" "$root/restic-cache"

exec podman run --rm --name ol-restic --hostname overleaf \
  --env-file /etc/overleaf/backup.env \
  --security-opt label=disable \
  -v "$root/staging:/staging:ro" \
  -v "$root/restore:/restore" \
  -v "$root/restic-cache:/root/.cache/restic" \
  -v /etc/overleaf/restic-ssh:/root/.ssh:ro \
  "$image" "$@"
