#!/bin/bash
# Usage: publish_log.sh <folder> <commit message>
# Copies a report folder onto the `ci-logs` branch so it can be read with plain git.
set -euo pipefail
SRC="$1"; MSG="$2"
for i in 1 2 3 4; do
  cd "$(mktemp -d)"
  git init -q
  git config user.name "barq-ci"
  git config user.email "barq-ci@users.noreply.github.com"
  git remote add origin "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
  if git fetch -q --depth 1 origin ci-logs 2>/dev/null; then git checkout -q -b ci-logs FETCH_HEAD; else git checkout -q --orphan ci-logs; fi
  cp -R "$SRC"/. .
  git add -A
  git commit -q -m "$MSG" || exit 0
  git push -q origin ci-logs && exit 0
  sleep $((i * 4))
done
echo "could not push the report" >&2
