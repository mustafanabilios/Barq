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
for s in welcome home what looking who receive incoming scan joining web linked waiting strike progress hint reconnecting strikeget getting reveal done sent failed; do
  shoot "$DEV" ar $s "ar-$s"
done
for s in home who receive progress done; do shoot "$DEV" en $s "en-$s"; done
# The moving picture in real time.
xcrun simctl terminate "$DEV" $ID 2>/dev/null || true
xcrun simctl io "$DEV" recordVideo --codec h264 --force "$OUT/live.mov" & FILM=$!
sleep 2
xcrun simctl launch "$DEV" $ID -demo live -AppleLanguages "(ar)" -AppleLocale ar > /dev/null
sleep 19
kill -INT $FILM; wait $FILM || true
xcrun simctl ui "$DEV" appearance dark
for s in home waiting strike progress getting reveal done; do shoot "$DEV" ar $s "dark-$s"; done
if [ -n "$SMALL" ]; then
  boot "$SMALL"
  WAIT=5
  for s in home linked who web waiting progress hint done sent failed scan; do shoot "$SMALL" ar $s "small-$s"; done
fi
echo "$(ls "$OUT" | wc -l) screenshots"
