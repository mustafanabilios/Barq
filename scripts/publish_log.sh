#!/bin/bash
# Usage: publish_log.sh <file> <name-on-branch> <commit message>
# Stores CI reports on the `ci-logs` branch so they can be read with plain git.
set -euo pipefail
SRC="$1"; NAME="$2"; MSG="$3"
DIR="$(mktemp -d)"
cd "$DIR"
git init -q
git config user.name "barq-ci"
git config user.email "barq-ci@users.noreply.github.com"
git remote add origin "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
if git fetch -q --depth 1 origin ci-logs 2>/dev/null; then
  git checkout -q -b ci-logs FETCH_HEAD
else
  git checkout -q --orphan ci-logs
fi
cp "$SRC" "$NAME"
git add "$NAME"
git commit -q -m "$MSG" || exit 0
for i in 1 2 3; do
  git push -q origin ci-logs && exit 0
  sleep 3
  git fetch -q --depth 1 origin ci-logs && git rebase -q FETCH_HEAD || true
done
echo "could not push log" >&2
