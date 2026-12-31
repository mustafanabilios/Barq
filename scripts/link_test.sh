#!/bin/bash
# The link of the App Store event (barq://computer) in the simulator: Barq closed, Barq open, and before the first pages are done.
# link_test.sh <Barq.app> <output folder>
set -uo pipefail
APP="$1"; OUT="$2"; ID=com.mustafanabil.barq; mkdir -p "$OUT"; W="$(mktemp -d)"
D=$(xcrun simctl list devices available | grep -E "iPhone (17|16)( Pro)? \(" | tail -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$D" 2>/dev/null; xcrun simctl bootstatus "$D" -b > /dev/null; xcrun simctl install "$D" "$APP"
LOG="$(xcrun simctl get_app_container "$D" $ID data)/Library/Caches/connections.log"
# iOS asks once whether the simulator may open Barq. That question is not what this tests.
xcrun simctl spawn "$D" defaults write com.apple.launchservices.schemeapproval "com.apple.CoreSimulator.CoreSimulatorBridge-->barq" $ID
shot() { xcrun simctl io "$D" screenshot --type=png "$W/x.png" > /dev/null 2>&1; sips -Z 1000 -s format jpeg -s formatOptions 70 "$W/x.png" --out "$OUT/$1.jpg" > /dev/null; }
seen() { grep -c "screen: computer" "$LOG" 2>/dev/null || true; }
CODE=0
step() { # name, how many times the screen must have appeared by now
  sleep 6; shot "$1"; local n; n=$(seen); n=${n:-0}
  if [ "$n" -ge "$2" ]; then echo "  OK $1"; else echo "  WRONG $1: the computer screen appeared $n times, not $2"; CODE=1; fi
}
xcrun simctl openurl "$D" barq://computer; sleep 25; shot 0-first-pages      # the very first start is slow
xcrun simctl terminate "$D" $ID
for k in onboarded sawIntro; do xcrun simctl spawn "$D" defaults write $ID $k -bool YES; done
: > "$LOG" 2>/dev/null
xcrun simctl openurl "$D" barq://computer; step 1-was-closed 1
xcrun simctl terminate "$D" $ID; xcrun simctl launch "$D" $ID > /dev/null; sleep 6; shot 2-home
xcrun simctl openurl "$D" barq://computer; step 3-was-open 2
xcrun simctl openurl "$D" barq://computer; step 4-already-there 2
xcrun simctl openurl "$D" barq://nothing; sleep 2; shot 5-unknown-link
xcrun simctl listapps "$D" > /dev/null; xcrun simctl spawn "$D" launchctl list | grep -q "UIKitApplication:$ID" && echo "  OK still running" || { echo "  WRONG Barq is gone"; CODE=1; }
tail -40 "$LOG"
[ $CODE = 0 ] && echo "LINK PASSED" || echo "LINK FAILED"
exit $CODE
