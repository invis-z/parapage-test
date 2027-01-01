#!/bin/bash
# Replace the live state with a restic snapshot. The old state is kept next to
# it as live.before-<timestamp>.
# Usage: ol-restore.sh [snapshot-id]   (default: latest)
set -euo pipefail

snapshot=${1:-latest}
root=${OL_ROOT:-/var/lib/ol}
restic=${OL_RESTIC:-/opt/overleaf/bin/ol-restic.sh}
# In this order, so that Caddy closes the door first when stopping. Starting
# sorts itself out through the units' own dependencies.
units=(ol-caddy.service ol-app.service ol-mongo.service ol-valkey.service)

rm -rf "$root/restore"
"$restic" restore "$snapshot:/staging" --target /restore
[ -d "$root/restore/mongo" ] || { echo "snapshot has no mongo data" >&2; exit 1; }

systemctl stop "${units[@]}"
old="$root/live.before-$(date -u +%Y%m%dT%H%M%SZ)"
mv "$root/live" "$old"
mv "$root/restore" "$root/live"
systemctl start "${units[@]}"
echo "Restored $snapshot. Previous state: $old"
