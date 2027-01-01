#!/bin/bash
# Cold backup: stop the stack, copy its state, start it again, then upload and
# verify. Downtime is the copy only, and the stack is restarted on any failure.
set -euo pipefail

root=${OL_ROOT:-/var/lib/ol}
restic=${OL_RESTIC:-/opt/overleaf/bin/ol-restic.sh}
# In this order, so that Caddy closes the door first when stopping. Starting
# sorts itself out through the units' own dependencies.
units=(ol-caddy.service ol-app.service ol-mongo.service ol-valkey.service)

start_stack() {
  systemctl start "${units[@]}"
}
trap start_stack EXIT

systemctl stop "${units[@]}"
rm -rf "$root/staging"
mkdir -p "$root/staging"
cp -a --reflink=auto "$root/live/." "$root/staging/"
start_stack
trap - EXIT

# Exit code 10 = repository does not exist yet
rc=0
"$restic" cat config > /dev/null || rc=$?
if [ "$rc" -eq 10 ]; then
  "$restic" init
elif [ "$rc" -ne 0 ]; then
  exit "$rc"
fi

"$restic" backup /staging --tag overleaf-cold
"$restic" check --read-data-subset=5%
