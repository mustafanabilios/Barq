#!/bin/bash
# Chooses files and photos in the real app with a simulated finger, many times.
# Usage: pick_test.sh <report file> [older commit whose app is tested instead]
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="$1"; ID=com.mustafanabil.barq; T="${RUNNER_TEMP:-/tmp}"
if [ -n "${2:-}" ]; then
  git fetch -q --depth 1 origin "$2"
  rm -rf Barq && git checkout -q "$2" -- Barq && T="$T/older" && mkdir -p "$T" && xcodegen generate > /dev/null
fi
DEV=$(xcrun simctl list devices available | grep -E "iPhone (17|16)( Pro)? \(" | head -1 | grep -oE "[0-9A-F-]{36}")
xcodebuild build-for-testing -project Barq.xcodeproj -scheme Barq -configuration Debug -destination "id=$DEV" \
  -derivedDataPath "$T/dd" CODE_SIGNING_ALLOWED=NO > "$T/pick-build.log" 2>&1 || { grep -E "error:" "$T/pick-build.log" | sort -u | head -20 | tee "$OUT"; exit 1; }
xcrun simctl boot "$DEV" 2>/dev/null; xcrun simctl bootstatus "$DEV" -b > /dev/null
xcrun simctl install "$DEV" "$T/dd/Build/Products/Debug-iphonesimulator/Barq.app"
DOCS="$(xcrun simctl get_app_container "$DEV" $ID data)/Documents"
mkdir -p "$DOCS"
for i in 1 2 3 4; do head -c $((i * 40000000)) /dev/urandom > "$DOCS/report $i.pdf"; done
# The first look at the Files picker is slow on a fresh simulator.
xcodebuild test-without-building -project Barq.xcodeproj -scheme Barq -destination "id=$DEV" -derivedDataPath "$T/dd" \
  CODE_SIGNING_ALLOWED=NO > "$T/pick.log" 2>&1
CODE=$?
{ grep -E "^PICK|^ +(Element|Application|Window|Cell|Button|Image|Other|StaticText|NavigationBar|TabBar)|error:|Test Case .*(passed|failed)" "$T/pick.log" | cut -c1-220 | head -220; echo "exit $CODE"
  echo "-- what the app says"; cat "$(xcrun simctl get_app_container "$DEV" $ID data)/Library/Caches/connections.log" 2>/dev/null | tail -250; echo; } | tee "$OUT"
exit $CODE
