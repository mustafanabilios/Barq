#!/bin/bash
# Somebody sends a film to a computer and leaves Barq in the middle. The real app on a simulated iPhone; this script is the computer.
# Usage: leave_test.sh <Barq.app> <report folder>
set -uo pipefail
APP="$1"; OUT="$2"; ID=com.mustafanabil.barq; mkdir -p "$OUT"; exec > >(tee "$OUT/leave.txt") 2>&1
CODE=0; W="$(mktemp -d)"
TOOL="$W/reclaim"; clang -o "$TOOL" "$(dirname "$0")/../interop/c/reclaim.c" 2>&1 | tail -3
D=$(xcrun simctl list devices available | grep -E "iPhone (17|16)( Pro)? \(" | tail -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl list devices | grep "$D"
xcrun simctl boot "$D" 2>/dev/null; xcrun simctl bootstatus "$D" -b > /dev/null; xcrun simctl install "$D" "$APP"
DOCS="$(xcrun simctl get_app_container "$D" $ID data)/Documents"
size() { stat -f %z "$1" 2>/dev/null || echo 0; }
shot() { xcrun simctl io "$D" screenshot --type=png "$W/x.png" > /dev/null 2>&1; sips -Z 1000 -s format jpeg -s formatOptions 70 "$W/x.png" --out "$OUT/leave-$1.jpg" > /dev/null; }
open_app() { # size of the film in MB
  xcrun simctl terminate "$D" $ID > /dev/null 2>&1; : > "$DOCS/auto.log" 2>/dev/null
  xcrun simctl launch "$D" $ID -auto web -size "$1" > /dev/null
  for _ in $(seq 60); do grep -q " ready " "$DOCS/auto.log" 2>/dev/null && break; sleep 1; done
  read -r _ _ PORT KEY FILE FILM < <(grep " ready " "$DOCS/auto.log")
  B="http://127.0.0.1:$PORT"; Q="k=$KEY&c=computer"
  for _ in $(seq 30); do curl -s -m 3 "$B/api/state?$Q" | grep -q approved && break; sleep 0.5; done
  curl -s -m 5 -X POST "$B/api/begin?$Q" -d "{\"files\":1,\"bytes\":$(size "$FILM")}" > /dev/null
}
away() { # seconds: watches how much arrives
  local before now; before=$(size "$1")
  for s in $(seq 5 5 "$2"); do sleep 5; now=$(size "$1"); printf '   %3d s away: %5.1f MB/s\n' "$s" "$(echo "($now - $before) / 5000000" | bc -l)"; before=$now; done
}

process() { xcrun simctl spawn "$D" launchctl list 2>/dev/null | awk '/UIKitApplication:com.mustafanabil.barq/{print $1; exit}'; }
policy() { echo "-- how the system treats Barq, $1"; sudo -n taskinfo "$(process)" 2>&1 | grep -iE "policy|role|bg|throttl|qos|latency|suspend|tier|boost" | sort | uniq -c | sort -rn | head -40; top -l 1 -n 8 -o cpu -stats pid,command,cpu,pri,state 2>/dev/null | tail -9; }
memory() { echo "   straight from memory, $1: $(curl -s -m 4 -o /dev/null -w '%{speed_download}' "$B/api/speed?$Q&bytes=4000000000") B/s"; }

fast() { # how fast a computer gets the film, without a limit
  local n; n=$(curl -s -m "$2" -o /dev/null -w '%{speed_download}' "$B/api/file/$FILE?$Q"); echo "   $1: $(echo "$n / 1000000" | bc) MB/s"; }
xcrun simctl launch "$D" com.apple.Preferences > /dev/null; sleep 20      # opening it for the first time keeps this Mac busy

echo "== how fast, on the screen and away"
open_app 1500; sleep 4
fast "on the screen" 6; memory "on the screen"; policy "on the screen"; fast "on the screen" 6
xcrun simctl launch "$D" com.apple.Preferences > /dev/null; sleep 1.5
fast away 5; memory away; fast away 5; policy away; fast away 5
xcrun simctl launch "$D" $ID > /dev/null; sleep 3; fast "back on the screen" 5
cat "$DOCS/auto.log"

echo "== left for 100 seconds, at 6 MB/s"
open_app 900
curl -s --limit-rate 6M -m 330 -o "$W/film" "$B/api/file/$FILE?$Q" & COMPUTER=$!
sleep 6; shot moving
xcrun simctl launch "$D" com.apple.Preferences > /dev/null; sleep 2; shot left
away "$W/film" 100
xcrun simctl launch "$D" $ID > /dev/null; echo "   back"; sleep 4; shot back
wait $COMPUTER; echo "   the computer's download ended with $?"
if ! cmp -s "$W/film" "$FILM"; then echo "   $(size "$W/film") of $(size "$FILM") bytes, resuming"; curl -s -m 60 -C - -o "$W/film" "$B/api/file/$FILE?$Q"; fi
cmp "$W/film" "$FILM" && echo "OK the film is whole" || { echo "WRONG"; CODE=1; }
sleep 6; shot done; grep -q "review: asked" "$DOCS/auto.log" && echo "OK Barq asks for a rating afterwards" || { echo "WRONG: no question about a rating"; CODE=1; }
cat "$DOCS/auto.log"

echo "== stopped by iOS, sockets gone, opened again after 60 seconds"
open_app 400
curl -s --limit-rate 4M -m 120 -o "$W/film2" "$B/api/file/$FILE?$Q" & COMPUTER=$!
sleep 6; xcrun simctl launch "$D" com.apple.Preferences > /dev/null; sleep 45
sudo -n "$TOOL" "$(process)"; sleep 15
xcrun simctl launch "$D" $ID > /dev/null; sleep 5
kill $COMPUTER 2>/dev/null; wait $COMPUTER 2>/dev/null; GOT=$(size "$W/film2"); echo "   $GOT bytes had arrived"
curl -s -m 60 -C - -o "$W/film2" "$B/api/file/$FILE?$Q"
cmp "$W/film2" "$FILM" && [ "$GOT" -gt 1000000 ] && echo "OK goes on where it stopped" || { echo "WRONG, $(size "$W/film2") bytes"; CODE=1; }
cat "$DOCS/auto.log"
[ $CODE = 0 ] && echo "LEAVE TEST PASSED" || echo "LEAVE TEST FAILED"
exit $CODE
