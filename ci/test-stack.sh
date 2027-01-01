#!/bin/bash
# Boot the stack, require a login page within two minutes, then use every
# feature we add: a sandboxed compile, comments, the symbol palette and the
# template gallery. Everything goes through Caddy, as on the server.
# Usage: test-stack.sh <app image> <mongo image> <valkey image>
# Needs Node.js and Chrome (CHROME_PATH), and `npm ci` in ci/e2e.
set -euo pipefail

app=$1 mongo=$2 valkey=$3
here=$(cd "$(dirname "$0")" && pwd)
net=ol-smoke
data=$(mktemp -d)
web=$(mktemp -d)

cleanup() {
  docker rm -fv smoke-caddy smoke-app ol-mongo smoke-valkey > /dev/null 2>&1 || true
  docker ps -aq --filter name='^project-' | xargs -r docker rm -f > /dev/null 2>&1 || true
  docker network rm "$net" > /dev/null 2>&1 || true
  # Files belong to the container's users
  docker run --rm --entrypoint find -v "$data:/data" -v "$web:/web" "$app" /data /web -mindepth 1 -delete > /dev/null 2>&1 || true
  rmdir "$data" 2> /dev/null || true
  rm -rf "${web:?}"
}
trap cleanup EXIT

fail() {
  echo "::error::$1"
  docker logs --tail 30 ol-mongo 2>&1 | cut -c1-500 || true
  docker logs --tail 60 smoke-app 2>&1 || true
  docker logs --tail 20 smoke-caddy 2>&1 || true
  docker exec smoke-app sh -c '
    for f in web clsi; do
      echo "== $f.log"; tail -n 400 /var/log/overleaf/$f.log | grep -E "\"level\":(50|60)|Error|^ " | tail -n 30
    done' 2>&1 | cut -c1-1500 || true
  exit 1
}

docker network create "$net" > /dev/null
docker run -d --name smoke-valkey --network "$net" "$valkey" valkey-server --appendonly yes > /dev/null
# Same name and health check as in production
docker run -d --name ol-mongo --network "$net" \
  -v "$here/../flatcar/mongo:/etc/overleaf-mongo:ro" \
  "$mongo" mongod --replSet overleaf --bind_ip_all > /dev/null

for _ in $(seq 30); do
  docker exec ol-mongo mongosh --quiet /etc/overleaf-mongo/health.js > /dev/null 2>&1 && mongo_ok=1 && break
  sleep 2
done
[ "${mongo_ok:-}" ] || fail "MongoDB did not become healthy"

# The real TeX Live image is several GB. The small TeX Live inside the Overleaf
# image exercises the same sandbox code.
year=$(docker run --rm --entrypoint sh "$app" -c 'ls /usr/local/texlive | grep -E "^[0-9]{4}$"')
tex=ol-test/texlive:$year.1
printf 'FROM %s\nENTRYPOINT []\n' "$app" | docker build -q -t "$tex" - > /dev/null

docker run -d --name smoke-app --network "$net" -p 127.0.0.1:18080:80 \
  -v "$data:/var/lib/overleaf" \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e OVERLEAF_MONGO_URL='mongodb://ol-mongo:27017/sharelatex?replicaSet=overleaf' \
  -e OVERLEAF_REDIS_HOST=smoke-valkey \
  -e REDIS_HOST=smoke-valkey \
  -e OVERLEAF_SITE_URL=https://localhost:18443 \
  -e OVERLEAF_HEADER_EXTRAS='[{"text":"Templates","url":"/templates/"}]' \
  -e OVERLEAF_INVITE_TOKEN_SECRET=c21va2UtdGVzdC1vbmx5LXNtb2tlLXRlc3Qtb25seSE= \
  -e SANDBOXED_COMPILES=true \
  -e SANDBOXED_COMPILES_HOST_DIR_COMPILES="$data/data/compiles" \
  -e SANDBOXED_COMPILES_HOST_DIR_OUTPUT="$data/data/output" \
  -e COMPILE_MEMORY_LIMIT_BYTES=1073741824 \
  -e TEXLIVE_IMAGE_USER=www-data \
  -e TEX_LIVE_DOCKER_IMAGE="$tex" \
  -e ALL_TEX_LIVE_DOCKER_IMAGES="$tex" \
  -e ALL_TEX_LIVE_DOCKER_IMAGE_NAMES=Test \
  -e ALLOWED_IMAGES="$tex" \
  -e IMAGE_ROOT=ol-test \
  "$app" > /dev/null

SECONDS=0
until curl -fsS -o /dev/null http://127.0.0.1:18080/login 2> /dev/null; do
  [ "$SECONDS" -lt 120 ] || fail "No login page after 120s"
  sleep 2
done
echo "Login page up after ${SECONDS}s"

# Two templates: a folder with a subfolder, a picture and a preview, and a ZIP
mkdir -p "$web/certs" "$web/templates/my-letter/parts"
png=iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==
base64 -d <<< "$png" | tee "$web/templates/my-letter/preview.png" > "$web/templates/my-letter/logo.png"
printf '%s\n' '\documentclass{article}\title{Not the project name}' '\begin{document}\input{parts/body}\end{document}' > "$web/templates/my-letter/main.tex"
echo 'Dear gallery' > "$web/templates/my-letter/parts/body.tex"
touch "$web/templates/my-letter/main.log"
(cd "$web/templates/my-letter" && python3 -m zipfile -c ../report.zip main.tex parts/)
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=localhost \
  -keyout "$web/certs/privkey.pem" -out "$web/certs/fullchain.pem" 2> /dev/null
sed -e 's/@DOMAIN@/localhost/' -e 's/ol-app:80/smoke-app:80/' "$here/../flatcar/Caddyfile" > "$web/Caddyfile"
chmod -R a+rX "$web"
caddy=$(sed -n 's/^Image=//p' "$here/../flatcar/quadlets/ol-caddy.container")
docker run -d --name smoke-caddy --network "$net" -p 127.0.0.1:18443:443 \
  -v "$web/Caddyfile:/etc/caddy/Caddyfile:ro" -v "$web/certs:/certs:ro" \
  -v "$here/../gallery:/srv/gallery:ro" -v "$web/templates:/srv/templates:ro" \
  "$caddy" > /dev/null

docker exec smoke-app curl -fsS --retry 10 --retry-delay 2 --retry-all-errors \
  http://127.0.0.1:3013/status || fail "CLSI (the compile service) is not running"

(cd "$here/e2e" && timeout 180 node features.mjs https://localhost:18443) || fail "A feature test failed"
docker ps -aq --filter name='^project-' | xargs -r docker inspect -f '{{.Config.Image}}' | grep -qxF "$tex" ||
  fail "The PDF was not compiled in a sandbox container"
echo "Compiled in a sandbox container"
