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
  # A slow Mac is still opening the app: look again.
  for _ in 1 2 3 4 5; do
    [ "$(stat -f %z "$OUT/$4.jpg")" -gt 20000 ] && break
    sleep 4
    xcrun simctl io "$1" screenshot --type=png "$RAW/$4.png" > /dev/null 2>&1
    sips -Z 1000 -s format jpeg -s formatOptions 70 "$RAW/$4.png" --out "$OUT/$4.jpg" > /dev/null
  done
}

boot() {
  xcrun simctl boot "$1" || true
  xcrun simctl bootstatus "$1" -b > /dev/null
  xcrun simctl install "$1" "$APP"
  xcrun simctl privacy "$1" grant camera $ID || true
}

film() { # The moving picture in real time.
  xcrun simctl terminate "$DEV" $ID 2>/dev/null || true
  python3 - "$DEV" "$OUT/${LIVE:-live}.mov" $ID "${LIVE:-live}" <<'PY'
import signal, subprocess, sys, time
device, out, app, demo = sys.argv[1:]
camera = subprocess.Popen(["xcrun", "simctl", "io", device, "recordVideo", "--codec", "h264", "--force", out])
time.sleep(3)
subprocess.run(["xcrun", "simctl", "launch", device, app, "-demo", demo, "-AppleLanguages", "(ar)", "-AppleLocale", "ar"], stdout=subprocess.DEVNULL, timeout=60)
time.sleep(22 if demo == "live" else 9)
camera.send_signal(signal.SIGINT)
try:
    camera.wait(40)
except subprocess.TimeoutExpired:
    camera.kill()
PY
  echo "-- slow moments of the moving picture"
  cat "$(xcrun simctl get_app_container "$DEV" $ID data)/Documents/motion.log" 2>/dev/null || echo none
}

NEW="review1 review2 review3 computerreview settings" # what this version changed
splash() { # moments of the splash
  for t in 0.2 0.3 0.5 0.66 0.8 1.0 1.3 1.42; do
    xcrun simctl terminate "$DEV" $ID 2>/dev/null || true
    xcrun simctl launch "$DEV" $ID -demo splash -splashClock $t > /dev/null
    sleep 2.5
    xcrun simctl io "$DEV" screenshot --type=png "$RAW/x.png" > /dev/null 2>&1
    sips -Z 1000 -s format jpeg -s formatOptions 70 "$RAW/x.png" --out "$OUT/splash-$t.jpg" > /dev/null
  done
}
MOVING="waiting strike progress hint reconnecting strikeget getting reveal done sent"
boot "$DEV"
if [ "${SET:-all}" = new ]; then
  for s in $NEW; do WAIT=4.5 shoot "$DEV" ar $s "ar-$s"; done
  for s in review1 review2 review3; do WAIT=4.5 shoot "$DEV" en $s "en-$s"; done
  WAIT=11 shoot "$DEV" ar reviewcard ar-reviewcard
  xcrun simctl ui "$DEV" appearance dark
  for s in review1 computerreview; do WAIT=4.5 shoot "$DEV" ar $s "dark-$s"; done
  if [ -n "$SMALL" ]; then
    boot "$SMALL"
    WAIT=6
    for s in $NEW; do shoot "$SMALL" de $s "small-$s"; done
    for s in review1 review2; do shoot "$SMALL" ru $s "small-ru-$s"; shoot "$SMALL" ja $s "small-ja-$s"; done
  fi
  echo "$(ls "$OUT" | wc -l) files"
  exit 0
fi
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
for s in intro1 intro2 intro3 intro4 welcome tips tipsandroid $NEW looking who receive incoming scan joining web $MOVING failed; do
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
