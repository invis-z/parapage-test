#!/bin/bash
# Merge a pull request from Dependabot that passed the tests, and publish it.
# Only plain version changes; with anything else, a human decides.
# Needs PR (its address), TESTED (the commit that was tested), BRANCH and GH_TOKEN.
set -euo pipefail

files=$(gh pr diff "$PR" --name-only)
unexpected=$(grep -vxE 'Dockerfile|databases/Dockerfile|\.github/workflows/build\.yml' <<< "$files" || true)
# Each changed line has to be a FROM or uses: line
unexpected+=$(gh pr diff "$PR" | grep -E '^[-+]' | grep -vE '^(---|\+\+\+) ' |
  grep -vE '^[-+](FROM | *(- )?uses: )' || true)
if [ -n "$unexpected" ]; then
  echo "::notice::More than versions changed, so this needs a review"
  exit 0
fi

gh pr merge "$PR" --squash --match-head-commit "$TESTED"
# GitHub starts no run for a merge by its own token, except when asked
gh workflow run build.yml --repo "$GITHUB_REPOSITORY" --ref "$BRANCH"
