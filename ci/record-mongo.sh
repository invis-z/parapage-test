#!/bin/bash
# When Overleaf has moved to another MongoDB line, write that to
# databases/Dockerfile, so that Dependabot follows it from there.
set -euo pipefail
cd "$(dirname "$0")/.."

overleaf=$(sed -n 's/^FROM sharelatex\/sharelatex:\([^@ ]*\).*/\1/p' Dockerfile)
image=$(ci/mongo-image.sh "$overleaf")
sed -i "s|^FROM mongo:.*|FROM $image|" databases/Dockerfile
if git diff --quiet; then
  echo "Nothing to change"
  exit 0
fi
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git commit -am "Follow Overleaf to ${image%%@*}"
git push || echo "::warning::Could not push. Put 'FROM $image' in databases/Dockerfile."
