#!/bin/bash
# Real screens for the App Store pictures, in every language.
# Usage: store_shots.sh <Barq.app> <output folder>
set -euo pipefail
APP="$1"; OUT="$2"; ID=com.mustafanabil.barq
RAW="$(mktemp -d)"
mkdir -p "$OUT"
find_device() { xcrun simctl list devices available | grep -E "$1" | head -1 | grep -oE "[0-9A-F-]{36}" || true; }
BIG=$(find_device "iPhone (17|16) Pro Max \(")
SMALL=$(find_device "iPhone SE")

boot() {
  xcrun simctl boot "$1" || true
  xcrun simctl bootstatus "$1" -b > /dev/null
  xcrun simctl install "$1" "$APP"
  xcrun simctl privacy "$1" grant camera $ID || true
  xcrun simctl status_bar "$1" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
}

shoot() { # device, language, locale, screen, name, width
  xcrun simctl terminate "$1" $ID 2>/dev/null || true
  xcrun simctl launch "$1" $ID -demo "$4" -AppleLanguages "($2)" -AppleLocale "$3" > /dev/null
  sleep "${WAIT:-2}"
  xcrun simctl io "$1" screenshot --type=png "$RAW/$5.png" > /dev/null 2>&1
  sips --resampleWidth "$6" -s format jpeg -s formatOptions 88 "$RAW/$5.png" --out "$OUT/$5.jpg" > /dev/null
  # A slow launch gives an empty screen: look again.
  for _ in 1 2 3; do
    [ "$(stat -f %z "$OUT/$5.jpg")" -gt $(( $6 * 60 )) ] && break
    echo "$5 was empty, trying again"
    sleep 4
    xcrun simctl io "$1" screenshot --type=png "$RAW/$5.png" > /dev/null 2>&1
    sips --resampleWidth "$6" -s format jpeg -s formatOptions 88 "$RAW/$5.png" --out "$OUT/$5.jpg" > /dev/null
  done
}

LANGS="en:en_US ar:ar es:es_ES fr:fr_FR de:de_DE pt-BR:pt_BR tr:tr_TR ru:ru_RU ja:ja_JP ko:ko_KR zh-Hans:zh_CN hi:hi_IN"
boot "$BIG"
WAIT=6 shoot "$BIG" en en_US home warmup 300
for pair in $LANGS; do
  l="${pair%%:*}"; loc="${pair##*:}"
  for s in ${SCREENS:-home what who progress linked receive reconnecting done}; do
    # "done" plays its little show first.
    if [ "$s" = done ]; then WAIT=6 shoot "$BIG" "$l" "$loc" "$s" "$l-$s" 1080; else shoot "$BIG" "$l" "$loc" "$s" "$l-$s" 1080; fi
  done
done
# The longest languages on the smallest iPhone.
if [ -n "$SMALL" ] && [ -z "${SCREENS:-}" ]; then
  boot "$SMALL"
  WAIT=6 shoot "$SMALL" en en_US home warmup 300
  for pair in de:de_DE ru:ru_RU fr:fr_FR hi:hi_IN; do
    l="${pair%%:*}"; loc="${pair##*:}"
    for s in home linked hint web failed scan; do WAIT=3 shoot "$SMALL" "$l" "$loc" "$s" "small-$l-$s" 500; done
  done
fi
echo "$(ls "$OUT" | wc -l) store screens"
