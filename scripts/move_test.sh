#!/bin/bash
# Moves a whole photo library between two simulated iPhones running the real app:
#   1. everything, while the receiver is left for another app half way and opened again
#   2. once more: nothing may go twice
#   3. new photos, and the sender's app is closed half way
#   4. started again: only the rest goes
# In the end both libraries must hold the same photos, with the same dates, places, hearts and Live Photos.
# Usage: move_test.sh <Barq.app> <report folder>
set -uo pipefail
APP="$1"; OUT="$2"; ID=com.mustafanabil.barq
cd "$(dirname "$0")/.."
mkdir -p "$OUT"; L="$OUT/move.txt"; : > "$L"
say() { echo "[$((SECONDS / 60)):$(printf %02d $((SECONDS % 60)))] $*" | tee -a "$L"; }
W="$(mktemp -d)"
# The simulator's own tool sometimes never comes back.
sim() { perl -e 'alarm shift; exec @ARGV' "${LIMIT:-240}" xcrun simctl "$@" || say "simctl $1 $2: $?"; }
swiftc -O -swift-version 5 -suppress-warnings -o "$W/make" scripts/make_library.swift 2>&1 | grep error: | tee -a "$L"
clang -o "$W/reclaim" interop/c/reclaim.c 2>&1 | grep error: | tee -a "$L"
within() { perl -e 'alarm shift; exec @ARGV' "$@"; }
within 200 "$W/make" "$W/a" 1 60 videos 2>&1 | tee -a "$L"
within 60 "$W/make" "$W/b" 100 40 2>&1 | tee -a "$L"
say "$(ls "$W/a" "$W/b" | grep -c IMG) files made"
IDS=($(xcrun simctl list devices available | grep -E "iPhone" | grep -oE "[0-9A-F-]{36}" | head -2))
R="${IDS[0]}"; S="${IDS[1]}"
for d in "$R" "$S"; do
  LIMIT=600 sim bootstatus "$d" -b > /dev/null
  LIMIT=300 sim install "$d" "$APP"
  say "a phone is ready"
  bash scripts/photo_access.sh "$d" 2>&1 | tee -a "$L"
done
# The very first picture takes a fresh simulator minutes to file away. That is not what is being measured.
"$W/make" "$W/c" 900 1; LIMIT=600 sim addmedia "$R" "$W"/c/* 2>&1 | tee -a "$L"
LIMIT=240 sim addmedia "$S" "$W"/a/* 2>&1 | tee -a "$L"
sleep 5; say "60 photos and videos are in the library"
look() { sim io "$1" screenshot --type=jpeg "$OUT/$2.jpg" > /dev/null 2>&1; sips -Z 700 "$OUT/$2.jpg" > /dev/null 2>&1; }
DATA() { xcrun simctl get_app_container "$1" $ID data; }
RD="$(DATA "$R")/Documents"; SDATA="$(DATA "$S")"; SD="$SDATA/Documents"
start() { # device, documents folder, options
  local d="$1" docs="$2" before; shift 2
  before=$(grep -c "ready" "$docs/auto.log" 2>/dev/null)
  for _ in 1 2 3; do
    sim terminate "$d" $ID > /dev/null 2>&1
    sim launch "$d" $ID "$@" > /dev/null 2>&1
    for _ in $(seq "${PATIENCE:-60}"); do [ "$(grep -c "ready" "$docs/auto.log" 2>/dev/null)" -gt "${before:-0}" ] 2>/dev/null && return; sleep 1; done
  done
  say "$* never started"; tail -5 "$docs/auto.log" 2>/dev/null; look "$d" never
}
moved() { cat "$SDATA"/Library/Application\ Support/moved-*.txt 2>/dev/null | wc -l | tr -d ' '; }
await() { for _ in $(seq "$2"); do grep -qE "$1" "$SD/auto.log" && return 0; sleep 1; done; say "waited too long for: $1"; return 1; }
listed() { # The receiver writes its library down after each move.
  for _ in $(seq 60); do [ "$(grep -c "library listed" "$RD/auto.log")" -ge "$1" ] && return; sleep 1; done; say "the receiver did not list its library"; }

# When the first move hangs: what are the receiver and its photo library waiting for?
stuck() {
  sleep 50; grep -qE " move 1 (OK|FAILED|nothing)" "$SD/auto.log" 2>/dev/null && return
  say "move 1 takes long, looking inside the receiver"
  { echo "== busiest"; top -l 2 -n 14 -o cpu -stats pid,command,cpu,time,state | tail -15; } > "$OUT/stuck.txt" 2>&1
  xcrun simctl spawn "$R" launchctl list 2>/dev/null | grep -E "UIKitApplication:$ID|photolibraryd|assetsd|photoanalysisd|mediaanalysisd|PhotoLibraryServices" > "$W/pids"
  cat "$W/pids" >> "$OUT/stuck.txt"
  while read -r pid _ name; do
    [ "$pid" = - ] && continue
    sample "$pid" 2 -file "$OUT/sample-$(echo "$name" | tr -c 'A-Za-z0-9\n' _ | cut -c1-50).txt" > /dev/null 2>&1
  done < "$W/pids"
  say "looked inside"
}
PATIENCE=900 start "$R" "$RD" -auto receive -photos YES -busyLibrary 25
say "$(grep "was busy" "$RD/auto.log" | tail -1)"
listed 1; cp "$RD/library.txt" "$W/r0.txt"
start "$S" "$SD" -auto move -moveBatch 12

say "== 1. everything, and the receiver leaves for a moment"
touch "$SD/go1"; stuck &
# The receiver's library is busy for the first 25 seconds. Both screens have to say so.
for _ in $(seq 100); do grep -q "says Saving" "$SD/auto.log" && break; sleep 0.3; done
look "$S" saving-sender; look "$R" saving-receiver
for _ in $(seq 400); do [ "$(moved)" -ge 12 ] && break; sleep 0.2; done
say "after $(moved) photos the receiver opens another app"
RP=$(xcrun simctl spawn "$R" launchctl list 2>/dev/null | awk '/UIKitApplication:com.mustafanabil.barq/{print $1; exit}')
xcrun simctl launch "$R" com.apple.Preferences > /dev/null; sleep 1
[ -n "$RP" ] && sudo -n "$W/reclaim" "$RP" 2>&1 | tee -a "$L"
sleep 6; xcrun simctl launch "$R" $ID > /dev/null
sleep 4; look "$S" sending; look "$R" receiving
await " move 1 (OK|FAILED|nothing)" 200
listed 2; cp "$RD/library.txt" "$W/r1.txt"; cp "$SD/library.txt" "$W/s1.txt"

say "== 2. the same again"
touch "$SD/go2"; await " move 2 (OK|FAILED|nothing)" 60

say "== 3. 40 new photos, and the sender's app is closed half way"
LIMIT=240 sim addmedia "$S" "$W"/b/* 2>&1 | tee -a "$L"; sleep 4
# Tiny batches, so that there is time to close it.
start "$S" "$SD" -auto move -moveBatch 1
B=$(moved)
SP=$(xcrun simctl spawn "$S" launchctl list 2>/dev/null | awk '/UIKitApplication:com.mustafanabil.barq/{print $1; exit}')
touch "$SD/go3"
for _ in $(seq 400); do [ "$(moved)" -ge $((B + 5)) ] && break; sleep 0.1; done
kill -9 "$SP"; sleep 1; say "closed after $(( $(moved) - B )) of them"
start "$S" "$SD" -auto move -moveBatch 12

say "== 4. started again"
touch "$SD/go4"; await " move 4 (OK|FAILED|nothing)" 200
sleep 2; N=$(grep -c "library listed" "$RD/auto.log"); [ "$N" -lt 3 ] && listed 3
cp "$RD/library.txt" "$W/r2.txt"; cp "$SD/library.txt" "$W/s2.txt"

{ echo "== sender"; cat "$SD/auto.log"; echo; echo "== receiver"; cat "$RD/auto.log"; echo; } >> "$L"
python3 - "$W" <<'PY' | tee -a "$L"
import sys, collections
w = sys.argv[1]
read = lambda n: collections.Counter(l for l in open(f"{w}/{n}.txt").read().split("\n") if l)
good = True
for name, sent, had, now in (("first move", "s1", "r0", "r1"), ("in the end", "s2", "r0", "r2")):
    sent, had, now = read(sent), read(had), read(now)
    missing, extra = (sent + had) - now, now - (sent + had)
    live = sum(n for l, n in sent.items() if " live " in l); fav = sum(n for l, n in sent.items() if " fav " in l)
    print(f"{name}: {sum(sent.values())} photos and videos on the sender ({live} live, {fav} with a heart), {sum(missing.values())} missing or different, {sum(extra.values())} too many")
    for l in list(missing)[:6]: print("  missing", l[:230])
    for l in list(extra)[:6]: print("  extra  ", l[:230])
    good &= not missing and not extra
print("MOVE PASSED" if good else "MOVE FAILED")
PY
for log in "$SD" "$RD"; do grep -q "says Saving, advice about Wi-Fi: false" "$log/auto.log" || { say "$log never said Saving"; exit 1; }; done
grep -q "MOVE PASSED" "$L" && grep -q "move 2 nothing new" "$L" && grep -q " move 4 OK" "$L"
