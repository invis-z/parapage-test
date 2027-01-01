#!/bin/bash
# Get the HTTPS certificate, or renew it when it is due, and hand it to Caddy.
set -euo pipefail

image=docker.io/goacme/lego:v5.10.3@sha256:0fa29493509862be957ae838f71b1694dc62f57bd39deedad339b9d62d43bbf3
live=${OL_ROOT:-/var/lib/ol}/live
umask 077
mkdir -p "$live/lego" "$live/certs"

podman run --rm --name ol-lego \
  --env-file /etc/overleaf/acme.env \
  --security-opt label=disable \
  -v "$live/lego:/data" \
  "$image" run --accept-tos --path /data --cert.name overleaf \
  --email "@ACME_EMAIL@" --domains "@DOMAIN@"

new=$live/lego/certificates/overleaf
if cmp -s "$new.crt" "$live/certs/fullchain.pem" && cmp -s "$new.key" "$live/certs/privkey.pem"; then
  exit 0
fi
cp "$new.key" "$live/certs/privkey.pem"
cp "$new.crt" "$live/certs/fullchain.pem"

# The config did not change, so Caddy only looks at the files with --force. If
# it is not up yet, it reads them when it starts.
if systemctl is-active --quiet ol-caddy.service; then
  podman exec ol-caddy caddy reload --force --config /etc/caddy/Caddyfile
fi
