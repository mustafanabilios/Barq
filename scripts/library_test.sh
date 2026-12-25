#!/bin/bash
# One simulated iPhone copies its whole photo library with the code a move uses to read and to save photos.
# Everything must be there twice afterwards: same files, dates, places, hearts and Live Photos.
# Usage: library_test.sh <Barq.app> <report folder>
set -uo pipefail
APP="$1"; OUT="$2"; ID=com.mustafanabil.barq
cd "$(dirname "$0")/.."
mkdir -p "$OUT"; L="$OUT/copy.txt"; : > "$L"
say() { echo "[$((SECONDS / 60)):$(printf %02d $((SECONDS % 60)))] $*" | tee -a "$L"; }
W="$(mktemp -d)"
within() { perl -e 'alarm shift; exec @ARGV' "$@"; }
sim() { within "${LIMIT:-300}" xcrun simctl "$@" || say "simctl $1: $?"; }
swiftc -O -swift-version 5 -suppress-warnings -o "$W/make" scripts/make_library.swift 2>&1 | grep error: | tee -a "$L"
within 200 "$W/make" "$W/a" 1 60 videos 2>&1 | tee -a "$L"
D=$(xcrun simctl list devices available | grep -E "iPhone" | grep -oE "[0-9A-F-]{36}" | head -1)
LIMIT=900 sim bootstatus "$D" -b > /dev/null; say "the phone is ready"
sim install "$D" "$APP"
bash scripts/photo_access.sh "$D" 2>&1 | tee -a "$L"
LIMIT=400 sim addmedia "$D" "$W"/a/* 2>&1 | tee -a "$L"; sleep 5; say "photos added"
DOCS="$(xcrun simctl get_app_container "$D" $ID data)/Documents"
sim launch "$D" $ID -auto copy -photos YES -moveBatch 25 > /dev/null
for _ in $(seq 600); do grep -qE "copy (PASSED|FAILED:)" "$DOCS/auto.log" 2>/dev/null && break; sleep 1; done
xcrun simctl io "$D" screenshot --type=jpeg "$OUT/copy.jpg" > /dev/null 2>&1; sips -Z 700 "$OUT/copy.jpg" > /dev/null 2>&1
cat "$DOCS/auto.log" | tee -a "$L"; say "over"
grep -q "copy PASSED" "$L"
