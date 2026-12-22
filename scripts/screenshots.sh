#!/bin/bash
# Usage: screenshots.sh <Barq.app> <output folder>
set -euo pipefail
APP="$1"; OUT="$2"; ID=com.mustafanabil.barq
RAW="$(mktemp -d)"
mkdir -p "$OUT"
DEV=$(xcrun simctl list devices available | grep -E "iPhone (17|16)( Pro)? \(" | head -1 | grep -oE "[0-9A-F-]{36}")
SMALL=$(xcrun simctl list devices available | grep -E "iPhone SE" | head -1 | grep -oE "[0-9A-F-]{36}" || true)

shoot() { # device, language, screen, name
  xcrun simctl terminate "$1" $ID 2>/dev/null || true
  xcrun simctl launch "$1" $ID -demo "$3" -AppleLanguages "($2)" -AppleLocale "$2" > /dev/null
  sleep "${WAIT:-2.5}"
  xcrun simctl io "$1" screenshot --type=png "$RAW/$4.png" > /dev/null 2>&1
  sips -Z 1000 -s format jpeg -s formatOptions 70 "$RAW/$4.png" --out "$OUT/$4.jpg" > /dev/null
}

boot() {
  xcrun simctl boot "$1"
  xcrun simctl bootstatus "$1" -b > /dev/null
  xcrun simctl install "$1" "$APP"
  xcrun simctl privacy "$1" grant camera $ID || true
}

boot "$DEV"
for s in welcome home what looking who receive incoming scan joining getapp linked waiting progress hint reconnecting done failed; do
  shoot "$DEV" ar $s "ar-$s"
done
for s in home who receive progress done; do shoot "$DEV" en $s "en-$s"; done
xcrun simctl ui "$DEV" appearance dark
for s in home progress; do shoot "$DEV" ar $s "dark-$s"; done
if [ -n "$SMALL" ]; then
  boot "$SMALL"
  WAIT=5
  for s in home linked who getapp hint done failed scan; do shoot "$SMALL" ar $s "small-$s"; done
fi
echo "$(ls "$OUT" | wc -l) screenshots"
