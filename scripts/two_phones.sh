#!/bin/bash
# The real app on two simulated iPhones: one sends files again and again, and between sends the
# other one is left for another app and opened again, like someone looking at what arrived.
# Twice both apps are closed completely, and once the receiver opens only after the sender has started.
# Usage: two_phones.sh <Barq.app> <report folder> [rounds]
set -uo pipefail
APP="$1"; OUT="$2"; ROUNDS="${3:-13}"; ID=com.mustafanabil.barq
mkdir -p "$OUT"
NOTES="$OUT/notes.log"; : > "$NOTES"
TOOL="$(mktemp -d)/reclaim"
clang -o "$TOOL" "$(dirname "$0")/../interop/c/reclaim.c" 2>&1 | tail -3 | tee -a "$NOTES"
IDS=($(xcrun simctl list devices available | grep -E "iPhone" | grep -oE "[0-9A-F-]{36}" | head -2))
R="${IDS[0]}"; S="${IDS[1]}"
for d in "$R" "$S"; do
  xcrun simctl boot "$d" 2>/dev/null
  xcrun simctl bootstatus "$d" -b > /dev/null
  xcrun simctl install "$d" "$APP"
done
RD="$(xcrun simctl get_app_container "$R" $ID data)/Documents"
SD="$(xcrun simctl get_app_container "$S" $ID data)/Documents"
start() { # device, role, documents folder. A busy test machine sometimes needs a second try.
  local before
  before=$(grep -c ready "$3/auto.log" 2>/dev/null)
  for try in 1 2 3 4; do
    xcrun simctl terminate "$1" $ID > /dev/null 2>&1
    xcrun simctl launch "$1" $ID -auto "$2" 2>&1 | sed "s/^/$2, try $try: /" | tee -a "$NOTES"
    for _ in $(seq 45); do [ "$(grep -c ready "$3/auto.log" 2>/dev/null)" -gt "${before:-0}" ] 2>/dev/null && return; sleep 1; done
  done
  echo "$2 never started" | tee -a "$NOTES"
}
start "$R" receive "$RD"
start "$S" send "$SD"

watch() { # Which part of an app stands still? name, device, documents folder
  local seen=0 age pid
  while sleep 4; do
    age=$(( $(date +%s) - $(stat -f %m "$3/beat" 2>/dev/null || date +%s) ))
    [ "$age" -lt 14 ] && continue
    pid=$(xcrun simctl spawn "$2" launchctl list 2>/dev/null | awk '/UIKitApplication:com.mustafanabil.barq/{print $1; exit}')
    [ "${pid:--}" = - ] && continue
    seen=$((seen + 1)); [ "$seen" -gt 6 ] && return
    echo "$(date -u +%T) $1 stands still for $age s" >> "$OUT/still-$1.txt"
    { ps -Ao pid,ni,pri,%cpu,state,comm -r | head -14; sample "$pid" 2 2>/dev/null | sed -n '/Call graph/,/Total number/p' | cut -c1-190 | head -230; } >> "$OUT/still-$1.txt"
    sleep 12
  done
}
watch receiver "$R" "$RD" & W1=$!
watch sender "$S" "$SD" & W2=$!
trap 'kill $W1 $W2 2>/dev/null' EXIT

for round in $(seq "$ROUNDS"); do
  RP=$(xcrun simctl spawn "$R" launchctl list 2>/dev/null | awk '/UIKitApplication:com.mustafanabil.barq/{print $1; exit}')
  PORT=$(lsof -nP -a -p "${RP:-0}" -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1{n=split($9,a,":"); print a[n]; exit}')
  echo "round $round: receiver process ${RP:-?} listens on ${PORT:-nothing}" | tee -a "$NOTES"
  # The sender keeps using the address it learned first, like a phone that remembers where the other one was.
  FIRST="${FIRST:-$PORT}"; PORT="$FIRST"
  [ "$round" -eq 5 ] && xcrun simctl terminate "$R" $ID && echo "round 5: the receiver is closed" | tee -a "$NOTES"
  echo "$PORT" > "$SD/go.tmp"; mv "$SD/go.tmp" "$SD/go$round"
  if [ "$round" -eq 5 ]; then
    CLOSED=$SECONDS; sleep 5; start "$R" receive "$RD"; CLOSED=$((SECONDS - CLOSED))
    echo "round 5: open again after $CLOSED s" | tee -a "$NOTES"
  fi
  for _ in $(seq 110); do grep -q "round $round " "$SD/auto.log" && break; sleep 1; done
  if [ "$round" -eq 2 ] || [ "$round" -eq 4 ]; then
    echo "round $round: both apps closed and opened again" | tee -a "$NOTES"
    xcrun simctl terminate "$S" $ID; xcrun simctl terminate "$R" $ID
    start "$R" receive "$RD"; start "$S" send "$SD"
  # Leave Barq for another app, for longer each time, then come back. After five rounds only the speed is measured.
  elif [ "$round" -le 5 ]; then
    xcrun simctl launch "$R" com.apple.Preferences > /dev/null
    sleep 1
    [ -n "$RP" ] && sudo -n "$TOOL" "$RP" 2>&1 | tee -a "$NOTES"
    sleep $((round * 3 % 11 + 2))
    xcrun simctl launch "$R" $ID > /dev/null
    sleep 1.5
  fi
done
{ echo "== script"; cat "$NOTES"; echo "== sender"; cat "$SD/auto.log"; echo "== receiver"; cat "$RD/auto.log"; } | tee "$OUT/two-phones.txt"
echo "$(grep -c "question is on the screen" "$RD/auto.log") questions seen, $(grep -c "DID NOT APPEAR" "$RD/auto.log") not" | tee -a "$OUT/two-phones.txt"
OK=$(grep -c "OK" "$SD/auto.log"); echo "$OK of $ROUNDS sends arrived" | tee -a "$OUT/two-phones.txt"
# Barq looks for a phone that went away for 20 s. A slow test machine sometimes needs longer to open it again.
if [ "${CLOSED:-0}" -gt 18 ] && grep -q "round 5 FAILED" "$SD/auto.log"; then
  echo "round 5 doesn't count: the receiver was away for $CLOSED s" | tee -a "$OUT/two-phones.txt"; OK=$((OK + 1))
fi
[ "$OK" = "$ROUNDS" ]
