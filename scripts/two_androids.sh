#!/bin/bash
# Two emulators, two real Barq apps, nobody touching anything: one receives, the other finds it by Bluetooth, asks,
# joins its Wi-Fi Direct network and sends. Usage: two_androids.sh <app-debug.apk> <output folder>
set -uo pipefail
APK="$1"; OUT="$2"; mkdir -p "$OUT"; W="$(mktemp -d)"
APP=com.mustafanabil.barq; A="adb -s emulator-5554"; B="adb -s emulator-5556"; CODE=0
say() { echo "$(date +%T) $*"; }
shoot() { # adb, name
  $1 exec-out screencap -p > "$W/s.png"; python3 -c "
from PIL import Image; im = Image.open('$W/s.png').convert('RGB'); im.thumbnail((900, 900)); im.save('$OUT/$2.jpg', quality=70)" 2>/dev/null; }
logs() { $1 logcat -d -v time -s BarqTest:V BarqDoor:V BarqNet:V AndroidRuntime:E | tail -${2:-60}; }

export ANDROID_AVD_HOME="$W/avd"; mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd -f -n one -k "$IMAGE" -d pixel_6 > /dev/null
echo no | avdmanager create avd -f -n two -k "$IMAGE" -d pixel_6 > /dev/null
emulator -version | head -1
for n in "one 5554" "two 5556"; do set -- $n
  nohup emulator -avd $1 -port $2 -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect -memory 2560 -cores 2 > "$W/$1.log" 2>&1 &
done
sleep 12; pgrep -fc qemu-system > /dev/null || { echo "the emulators did not start"; tail -15 "$W/one.log"; exit 1; }
for d in "$A" "$B"; do timeout 400 $d wait-for-device; for i in $(seq 150); do [ "$($d shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done; done
sleep 1; [ "$(pgrep -fc qemu-system)" -ge 2 ] || { echo "an emulator did not start"; tail -15 "$W/one.log" "$W/two.log"; exit 1; }
say "both are up"; sleep 15

python3 - "$W/out" <<'PY'
import os, sys, zlib, struct
d = sys.argv[1]; os.makedirs(d)
def png(path, w, h):
    raw = b"".join(b"\0" + os.urandom(w * 3) for _ in range(h))
    chunk = lambda t, b: struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 1)) + chunk(b"IEND", b""))
for i in range(20): png(f"{d}/photo_{i}.png", 400, 300 + i)
open(d + "/ملف كبير.bin", "wb").write(os.urandom(60_000_000))
open(d + "/notes.txt", "wb").write(b"hello")
# Another photo with the same name.
os.makedirs(d + "2/again"); png(d + "2/again/photo_3.png", 410, 333)
PY
for d in "$A" "$B"; do
  $d install -r "$APK" > /dev/null
  for p in NEARBY_WIFI_DEVICES BLUETOOTH_SCAN BLUETOOTH_ADVERTISE BLUETOOTH_CONNECT READ_MEDIA_IMAGES READ_MEDIA_VIDEO ACCESS_MEDIA_LOCATION; do $d shell pm grant $APP android.permission.$p 2>&1 | head -1; done
  $d shell settings put global hide_error_dialogs 1
  $d shell svc wifi enable; $d shell cmd bluetooth_manager enable > /dev/null 2>&1 || $d shell svc bluetooth enable
  $d logcat -G 8M; $d logcat -c
done
$A shell settings put global device_name Sara; $B shell settings put global device_name Omar
sleep 5
for d in "$A" "$B"; do echo "wifi: $($d shell dumpsys wifi | grep -m1 'Wi-Fi is') bluetooth: $($d shell settings get global bluetooth_on)"; $d shell pm list features | grep -E "wifi.direct|bluetooth_le|wifi.aware"; done

fetch() { # adb itself sometimes loses an emulator for a moment
  for _ in 1 2 3 4; do timeout 60 $A wait-for-device; $A pull "/sdcard/$1/Barq/." "$W/in" > "$W/pull" 2>&1 && grep -q "files\? pulled" "$W/pull" && return; sleep 3; done; tail -1 "$W/pull"; }
wait_for() { # adb, text, seconds
  for _ in $(seq "$3"); do $1 logcat -d -s BarqTest:V | grep -q "$2" && return 0; sleep 1; done; return 1; }
clean() { for d in "$A" "$B"; do $d shell am force-stop $APP; $d shell rm -rf /sdcard/Pictures/Barq /sdcard/Movies/Barq /sdcard/Download/Barq; $d logcat -c; done; }

$B shell am start -W -n $APP/.MainActivity --es auto idle > /dev/null; sleep 4; shoot "$B" home
$B shell mkdir -p /sdcard/Android/data/$APP/files/out; $B push "$W/out/." /sdcard/Android/data/$APP/files/out/ > /dev/null 2>&1 || CODE=1
$B push "$W/out2/again" /sdcard/Android/data/$APP/files/out/ > /dev/null 2>&1 || CODE=1; cp "$W/out2/again/photo_3.png" "$W/again.png"

# In round 2 the sender's Wi-Fi is switched off in the middle. It has to come back by itself.
for round in $([ -n "${ONLY:-}" ] || echo 1 2); do
  say "== round $round"; clean
  $A shell am start -W -n $APP/.MainActivity --es auto receive > /dev/null; sleep 3; shoot "$A" "receive-$round"
  $B shell am start -W -n $APP/.MainActivity --es auto send > /dev/null
  sleep 2; shoot "$B" "who-$round"; sleep 2; shoot "$B" "asking-$round"; shoot "$A" "question-$round"
  if [ $round = 2 ]; then
    wait_for "$B" "joined after" 60; sleep 12; say "Wi-Fi off"; $B shell svc wifi disable; sleep 4; shoot "$B" lost-b; shoot "$A" lost-a; $B shell svc wifi enable; say "Wi-Fi on"
  fi
  if wait_for "$A" "finished:" 200 && wait_for "$B" "finished:" 20; then
    shoot "$A" "done-$round"
    rm -rf "$W/in"; mkdir -p "$W/in"; fetch Pictures; fetch Download
    # Two photos called photo_3.png: both have to be there, one of them under another name.
    [ "$(cat "$W/in"/photo_3*.png | wc -c)" = "$(cat "$W/out/photo_3.png" "$W/again.png" | wc -c)" ] && echo "OK both photos with the same name: $(ls "$W/in" | grep photo_3 | tr '\n' ' ')" || { ls "$W/in" | grep photo_3; CODE=1; }
    cmp -s "$W/in/photo_3.png" "$W/out/photo_3.png" || mv "$W/in/photo_3 (1).png" "$W/in/photo_3.png"; rm -f "$W/in/photo_3 (1).png"
    diff -r "$W/out" "$W/in" > "$W/diff" && echo "OK every file is the same: $(ls "$W/in" | wc -l)" || { head -5 "$W/diff"; CODE=1; }
  else
    say "did not finish"; CODE=1; shoot "$A" "stuck-a-$round"; shoot "$B" "stuck-b-$round"
  fi
  echo "-- receiver"; logs "$A"; echo "-- sender"; logs "$B"
  [ $CODE = 0 ] || break
done
if [ $CODE = 0 ] && [ -z "${ONLY:-}" ]; then
  say "== the whole gallery, with albums, from a phone that only has 2.4 GHz"; clean
  $B shell mkdir -p /sdcard/DCIM/Camera /sdcard/Pictures/Holiday
  for i in 1 2 3 4 5 6; do $B push "$W/out/photo_$i.png" /sdcard/DCIM/Camera/ > /dev/null 2>&1; done
  for i in 7 8 9; do $B push "$W/out/photo_$i.png" /sdcard/Pictures/Holiday/ > /dev/null 2>&1; done
  $B shell content call --method scan_volume --uri content://media --arg external_primary > /dev/null; sleep 3
  echo "in the sender's gallery: $($B shell content query --uri content://media/external/images/media --projection relative_path | sort | uniq -c | tr '\n' ' ')"
  $A shell am start -W -n $APP/.MainActivity --es auto receive > /dev/null; sleep 3
  $B shell am start -W -n $APP/.MainActivity --es auto sendall --ez old true > /dev/null; sleep 3; shoot "$A" questionall
  if wait_for "$A" "finished:" 120; then
    echo "camera: $($A shell ls /sdcard/DCIM/Camera | wc -l) of 6, holiday: $($A shell ls /sdcard/Pictures/Holiday | wc -l) of 3"
    [ "$($A shell ls /sdcard/DCIM/Camera | grep -c photo)" = 6 ] && [ "$($A shell ls /sdcard/Pictures/Holiday | grep -c photo)" = 3 ] && echo "OK albums kept" || CODE=1
    shoot "$A" moved-a; shoot "$B" moved-b
    # Emulators only have 2.4 GHz themselves, so what counts here is what the receiver wanted to do.
    PLAN=$($A logcat -d -s BarqNet:V | grep -o "plan \[.*\]" | tail -1); case "$PLAN" in *"band5"*|"") echo "WRONG plan for the old phone: ${PLAN:-none}"; CODE=1;; *) echo "OK a network the old phone can see: $PLAN";; esac
  else CODE=1; shoot "$A" stuck-a-all; shoot "$B" stuck-b-all; fi
  echo "-- receiver"; logs "$A" 30; echo "-- sender"; logs "$B" 30
fi
tap() { # adb, words on the screen: finds them and taps on them
  $1 shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1; $1 shell cat /sdcard/ui.xml > "$W/ui.xml" 2>/dev/null
  XY=$(python3 - "$W/ui.xml" "$2" <<'PY'
import re, sys
for node in re.findall(r"<node [^>]*>", open(sys.argv[1], errors="ignore").read()):
    text = " ".join(re.findall(r'(?:text|content-desc)="([^"]*)"', node))
    if re.search(sys.argv[2], text, re.I):
        a, b, c, d = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node).groups())
        if c > a and d > b: print((a + c) // 2, (b + d) // 2); break
PY
)
  [ -n "$XY" ] && $1 shell input tap $XY && echo "tapped: $2" || { echo "not on the screen: $2"; return 1; }; }

if [ $CODE = 0 ] && { [ -z "${ONLY:-}" ] || [ "${ONLY:-}" = gift ]; }; then
  say "== Barq for a phone that doesn't have it"
  $B uninstall $APP > /dev/null; $A shell am force-stop $APP; $A logcat -c
  $B shell "echo '_ --disable-fre --no-first-run --no-default-browser-check' > /data/local/tmp/chrome-command-line"; $B shell am set-debug-app --persistent com.android.chrome
  $A shell am start -W -n $APP/.MainActivity --es auto give > /dev/null; wait_for "$A" "gift DIRECT" 40; shoot "$A" gift-1
  read -r SSID PASS URL < <($A logcat -d -s BarqTest:V | sed -n 's/.*gift //p' | tail -1 | tr -d '\r'); echo "network $SSID at $URL"
  $B shell svc data enable; $B shell cmd wifi connect-network "$SSID" wpa2 "$PASS"
  for _ in $(seq 40); do $B shell cmd wifi status | grep -q "connected to.*$SSID" && break; sleep 1; done; say "$($B shell cmd wifi status | grep -m1 'connected to')"; sleep 3; shoot "$A" gift-2
  open_page() { $B shell am force-stop com.android.chrome; $B shell am start -W -a android.intent.action.VIEW -d "$URL" > /dev/null; sleep 12; tap "$B" "no thanks" > /dev/null && sleep 2; shoot "$B" "$1"; }
  $B shell dumpsys connectivity | grep -m1 "Active default network"; $B shell ip route get 192.168.49.1 2>&1 | head -1
  open_page gift-page-data; tap "$B" "Get Barq" || { say "without mobile data"; $B shell svc data disable; sleep 4; shoot "$B" gift-stay; open_page gift-page; tap "$B" "Get Barq" || CODE=1; }
  sleep 4; shoot "$B" gift-chrome; for _ in 1 2 3; do tap "$B" "download anyway|^keep|^download$" || break; sleep 3; done; for _ in $(seq 25); do $B shell ls /sdcard/Download/ 2>/dev/null | grep -q "barq.*apk$" && break; sleep 1; done; sleep 2; shoot "$A" gift-3; shoot "$B" gift-chrome-after
  $B shell ls -l /sdcard/Download/ | tail -2
  if $B shell ls /sdcard/Download/barq.apk > /dev/null 2>&1; then echo "OK downloaded in the browser"; else CODE=1; echo "WRONG: nothing in Downloads"; fi
  $B pull /sdcard/Download/barq.apk "$W/given.apk" > /dev/null; $A pull "$($A shell pm path $APP | sed 's/package://' | tr -d '\r')" "$W/mine.apk" > /dev/null
  cmp "$W/given.apk" "$W/mine.apk" && echo "OK the same Barq" || CODE=1
  $B shell cp /sdcard/Download/barq.apk /data/local/tmp/ && $B shell pm install /data/local/tmp/barq.apk && $B shell am start -W -n $APP/.MainActivity | grep Status; sleep 4; shoot "$B" gift-installed
  $B shell svc data enable; $B shell cmd wifi forget-network "$($B shell cmd wifi list-networks | grep "$SSID" | awk '{print $1}' | head -1)" > /dev/null 2>&1
fi
REAL="$(ls android/app/build/outputs/apk/release/*.apk 2>/dev/null | head -1)"
if [ $CODE = 0 ] && [ -n "$REAL" ] && [ "${ONLY:-}" != gift ]; then
  say "== the version people get, touched with a finger"
  $B shell mkdir -p /sdcard/DCIM/Camera; $B push "$W/out/photo_1.png" /sdcard/DCIM/Camera/ > /dev/null 2>&1; $B shell content call --method scan_volume --uri content://media --arg external_primary > /dev/null; sleep 3
  ID=$($B shell content query --uri content://media/external/images/media --projection _id | head -1 | sed 's/.*_id=//' | tr -d '\r')
  for d in "$A" "$B"; do
    $d uninstall $APP > /dev/null; $d install -r "$REAL" > /dev/null; $d logcat -c
    for p in NEARBY_WIFI_DEVICES BLUETOOTH_SCAN BLUETOOTH_ADVERTISE BLUETOOTH_CONNECT READ_MEDIA_IMAGES; do $d shell pm grant $APP android.permission.$p; done; done
  $A shell rm -rf /sdcard/Pictures/Barq
  $A shell am start -W -n $APP/.MainActivity > /dev/null; sleep 5; $A shell input tap 540 1500; sleep 2; shoot "$A" real-receive
  $B shell am start -W -a android.intent.action.SEND -t image/png --eu android.intent.extra.STREAM "content://media/external/images/media/$ID" --grant-read-uri-permission -n $APP/.MainActivity > /dev/null
  sleep 6; shoot "$B" real-who; $B shell input tap 288 830; sleep 4; shoot "$A" real-question; $A shell input tap 540 1964
  for _ in $(seq 40); do [ "$($A shell ls /sdcard/Pictures/Barq 2>/dev/null | grep -c png)" -ge 1 ] && break; sleep 1; done; sleep 3; shoot "$A" real-a; shoot "$B" real-b
  [ "$($A shell ls /sdcard/Pictures/Barq 2>/dev/null | grep -c png)" -ge 1 ] && echo "OK the real app sent it: $($A shell ls -l /sdcard/Pictures/Barq | tail -1)" || { CODE=1; logs "$A"; logs "$B"; }
  # The same version gives itself away: the code, the page, the file, and Android's own share sheet.
  $A shell am force-stop $APP; $A shell am start -W -n $APP/.MainActivity > /dev/null; sleep 5; $A shell input tap 289 2212; sleep 9; shoot "$A" real-give
  $A forward tcp:18080 tcp:8080 > /dev/null # the emulator has no curl, so ask from outside
  echo "page: $(curl -s -m 20 -H "Host: 192.168.49.1:8080" http://127.0.0.1:18080/ | grep -c "barq.apk") lines name the file"
  curl -s -m 60 -H "Host: 192.168.49.1:8080" -o "$W/given-real.apk" http://127.0.0.1:18080/barq.apk; $A forward --remove tcp:18080
  cmp "$W/given-real.apk" "$REAL" && echo "OK the real app gives itself: $(stat -c %s "$W/given-real.apk") bytes" || { CODE=1; logs "$A"; }
  sleep 3; shoot "$A" real-given
  $A shell am force-stop $APP; $A shell am start -W -n $APP/.MainActivity > /dev/null; sleep 5; $A shell input tap 289 2212; sleep 9; $A shell input tap 540 2212; sleep 4; shoot "$A" real-share
  $A shell dumpsys activity activities | grep -qiE "chooser|resolver" && echo "OK the share sheet opens" || { echo "WRONG: no share sheet"; CODE=1; logs "$A"; }
  $A shell input keyevent BACK
  $A install -r "$APK" > /dev/null 2>&1 || { $A uninstall $APP > /dev/null; $A install "$APK" > /dev/null; }
fi
if [ $CODE != 0 ]; then
  for d in "$A" "$B"; do echo "-- $d"; $d shell dumpsys wifip2p | grep -vE "^\s*rec\[" | head -40; $d logcat -d -v time | grep -iE "WifiP2p|p2p|supplicant|BtGatt|bt_btif|l2cap|advertis" | tail -60; done > "$OUT/radio.txt"
  tail -20 "$W/one.log"
fi

# The new screens
[ "${ONLY:-}" = real ] && { [ $CODE = 0 ] && echo "TWO ANDROIDS PASSED (only the real app)"; exit $CODE; }
D="$A"; say "== screens"
demo() { # language, screen, name
  $D shell am force-stop $APP; $D shell cmd locale set-app-locales $APP --locales "$1" > /dev/null 2>&1
  $D shell am start -W -n $APP/.MainActivity --es demo "$2" > /dev/null; sleep 1.6; shoot "$D" "$3"; }
for s in home give1 give2 give2b give3 looking news; do demo ar $s "ar-$s"; done
[ "${ONLY:-}" = gift ] || for s in home what who looking bluetooth receive question questionall asking joining sentno news permission; do demo ar $s "ar-$s"; done
for s in home who question give1; do demo en $s "en-$s"; done
$D shell cmd uimode night yes > /dev/null; for s in home who receive; do demo ar $s "dark-$s"; done; $D shell cmd uimode night no > /dev/null
$D shell wm size 720x1280; $D shell wm density 320
for s in home give1 give2 give3 looking code; do demo de $s "small-$s"; done
[ "${ONLY:-}" = gift ] || for s in what who sentno bluetooth receive question questionall news; do demo de $s "small-$s"; done
for s in home give1 looking sentno questionall; do demo ru $s "small-ru-$s"; done
[ $CODE = 0 ] && echo "TWO ANDROIDS PASSED" || echo "TWO ANDROIDS FAILED"
exit $CODE
