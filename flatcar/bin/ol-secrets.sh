#!/bin/bash
# Create any missing Overleaf secret once; existing values are never changed.
set -euo pipefail
umask 077

dir=${OL_ROOT:-/var/lib/ol}/live/secrets
mkdir -p "$dir"

for name in OVERLEAF_INVITE_TOKEN_SECRET CRYPTO_RANDOM OT_JWT_AUTH_KEY \
  WEB_API_PASSWORD STAGING_PASSWORD; do
  if [ ! -s "$dir/$name" ]; then
    head -c 32 /dev/urandom | base64 -w 0 | tr -d '+/=' > "$dir/$name.tmp"
    mv "$dir/$name.tmp" "$dir/$name"
  fi
done

# Two names for one password: history-v1's basic auth
if [ ! -s "$dir/V1_HISTORY_PASSWORD" ]; then
  cp "$dir/STAGING_PASSWORD" "$dir/V1_HISTORY_PASSWORD"
fi
