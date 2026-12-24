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

film() { # The moving picture in real time.
  xcrun simctl terminate "$DEV" $ID 2>/dev/null || true
  python3 - "$DEV" "$OUT/live.mov" $ID <<'PY'
import signal, subprocess, sys, time
device, out, app = sys.argv[1:]
camera = subprocess.Popen(["xcrun", "simctl", "io", device, "recordVideo", "--codec", "h264", "--force", out])
time.sleep(3)
subprocess.run(["xcrun", "simctl", "launch", device, app, "-demo", "live", "-AppleLanguages", "(ar)", "-AppleLocale", "ar"], stdout=subprocess.DEVNULL, timeout=60)
time.sleep(22)
camera.send_signal(signal.SIGINT)
try:
    camera.wait(40)
except subprocess.TimeoutExpired:
    camera.kill()
PY
  echo "-- slow moments of the moving picture"
  cat "$(xcrun simctl get_app_container "$DEV" $ID data)/Documents/motion.log" 2>/dev/null || echo none
}

MOVING="waiting strike progress hint reconnecting strikeget getting reveal done sent"
boot "$DEV"
if [ "${SET:-all}" = motion ]; then
  for s in $MOVING failed; do shoot "$DEV" ar $s "ar-$s"; done
  film || true
  xcrun simctl ui "$DEV" appearance dark
  for s in strike getting reveal; do shoot "$DEV" ar $s "dark-$s"; done
  if [ -n "$SMALL" ]; then
    boot "$SMALL"
    WAIT=5
    for s in waiting hint done sent; do shoot "$SMALL" ar $s "small-$s"; done
  fi
  echo "$(ls "$OUT" | wc -l) files"
  exit 0
fi
for s in welcome home what looking who receive incoming scan joining web linked $MOVING failed; do
  shoot "$DEV" ar $s "ar-$s"
done
for s in home who receive progress done; do shoot "$DEV" en $s "en-$s"; done
xcrun simctl ui "$DEV" appearance dark
for s in home waiting strike progress getting reveal done; do shoot "$DEV" ar $s "dark-$s"; done
if [ -n "$SMALL" ]; then
  boot "$SMALL"
  WAIT=5
  for s in home linked who web waiting progress hint done sent failed scan; do shoot "$SMALL" ar $s "small-$s"; done
fi
echo "$(ls "$OUT" | wc -l) screenshots"
