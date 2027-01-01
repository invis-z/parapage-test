#!/bin/bash
# Render the Butane config to flatcar/build/parapage.ign.
# Needs butane, plus site.env, backup.env and acme.env in flatcar/.
set -euo pipefail
cd "$(dirname "$0")/.."

for f in flatcar/{site,backup,acme}.env; do
  [ -f "$f" ] || { echo "Missing $f (copy $f.example)" >&2; exit 1; }
done
# shellcheck disable=SC1091
. flatcar/site.env
[ "${#TEMPLATES_PASSWORD}" -ge 20 ] || { echo "TEMPLATES_PASSWORD needs at least 20 characters" >&2; exit 1; }

build=flatcar/build
rm -rf "$build"
mkdir -p "$build/src/flatcar"
cp -r gallery "$build/src/"
cp -r flatcar/{Caddyfile,clsi-seccomp.json,sshd-templates.conf,parapage.bu,backup.env,acme.env,bin,mongo,quadlets,systemd} "$build/src/flatcar/"

password_hash=$(openssl passwd -6 -stdin <<< "$TEMPLATES_PASSWORD")
# GHCR paths are lowercase
owner=$(tr '[:upper:]' '[:lower:]' <<< "${OWNER:?}")
grep -rlE '@(OWNER|DOMAIN|ACME_EMAIL|SSH_PUBLIC_KEY|TEMPLATES_PASSWORD_HASH)@' "$build/src/flatcar" | xargs sed -i \
  -e "s|@OWNER@|$owner|g" \
  -e "s|@DOMAIN@|${DOMAIN:?}|g" \
  -e "s|@ACME_EMAIL@|${ACME_EMAIL:?}|g" \
  -e "s|@SSH_PUBLIC_KEY@|${SSH_PUBLIC_KEY:?}|g" \
  -e "s|@TEMPLATES_PASSWORD_HASH@|$password_hash|g"

# Contains credentials
umask 077
butane --strict --files-dir "$build/src" --output "$build/parapage.ign" \
  "$build/src/flatcar/parapage.bu"
echo "Wrote $build/parapage.ign"
