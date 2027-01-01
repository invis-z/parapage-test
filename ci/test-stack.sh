#!/bin/bash
# Start Overleaf with its databases, which may take two minutes, then use every
# feature the patches add in a real browser.
# Needs APP, MONGO_SRC and VALKEY_SRC (see versions.sh), Node.js and Chrome
# (CHROME_PATH), and `npm ci` in e2e/.
set -euo pipefail
cd "$(dirname "$0")"

compiles() { docker ps -aq --filter name='^project-'; }
cleanup() {
  if [ "${passed:-}" != yes ]; then
    docker compose logs --tail 60 || true
    docker compose exec overleaf sh -c 'tail -n 30 /var/log/overleaf/web.log /var/log/overleaf/clsi.log' | cut -c1-1500 || true
  fi
  compiles | xargs -r docker rm -f > /dev/null
  docker compose down --volumes > /dev/null 2>&1
}
trap cleanup EXIT

docker compose up --detach --build --quiet-pull --wait
(cd e2e && timeout 180 node features.mjs http://localhost:18080)
if ! compiles | xargs -r docker inspect -f '{{.Config.Image}}' | grep -q '^parapage-test/texlive:'; then
  echo "::error::The PDF was not compiled in a sandbox container"
  exit 1
fi
passed=yes
echo "Compiled in a sandbox container"
