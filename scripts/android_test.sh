#!/bin/bash
# Runs the real Android app on an emulator. A test client plays the iPhone: it pairs, sends files,
# and the app (in test mode) sends the saved files back. Everything must survive the round trip.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C.UTF-8
OUT="$1"; mkdir -p "$OUT"
W="$(mktemp -d)"
APP=com.mustafanabil.barq
JAVA="java -Dsun.jnu.encoding=UTF-8 -Dfile.encoding=UTF-8 -cp $W/classes"
trap 'adb logcat -d -t 400 AndroidRuntime:E "*:S" | tail -60' EXIT

mkdir -p "$W/classes" "$W/send" "$W/video"
head -c 400000000 /dev/urandom > "$W/video/big.bin"
javac -d "$W/classes" android/app/src/main/java/com/mustafanabil/barq/engine/*.java $(find interop/java -name '*.java')
python3 - "$W/send" <<'PY'
import os, sys, zlib, struct
d = sys.argv[1]
def png(path, w, h):
    raw = b"".join(b"\0" + os.urandom(w * 3) for _ in range(h))
    chunk = lambda t, b: struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 1)) + chunk(b"IEND", b""))
for i in range(80): png(f"{d}/photo_{i}.png", 900, 800 + i)
open(d + "/ملف كبير.bin", "wb").write(os.urandom(5_000_000))
open(d + "/notes.txt", "wb").write(b"hello")
PY

pip install -q pillow 2>/dev/null || pip install -q --break-system-packages pillow
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb shell pm grant $APP android.permission.NEARBY_WIFI_DEVICES
adb shell pm grant $APP android.permission.POST_NOTIFICATIONS 2>/dev/null || true

shoot() { adb exec-out screencap -p > "$W/s.png"; python3 -c "
from PIL import Image; im = Image.open('$W/s.png').convert('RGB'); im.thumbnail((1000, 1000)); im.save('$OUT/$1.jpg', quality=72)"; }

echo "== round trip through the real app"
adb forward tcp:47811 tcp:47800
adb reverse tcp:47900 tcp:47900
adb shell settings put global animator_duration_scale 1
adb shell settings put global hide_error_dialogs 1
round() { # folder, extra options
  # Leftovers would be saved again under other names.
  adb shell rm -rf /sdcard/Pictures/Barq /sdcard/Movies/Barq /sdcard/Download/Barq
  rm -rf "$W/back-$1"
  adb shell am force-stop $APP
  adb shell am start -W -n $APP/.MainActivity --ez test true ${2:-} > /dev/null
  sleep 4
  timeout 200 $JAVA Peer phone 47811 "$W/$1" "$W/back-$1" 47900
  adb logcat -d -s BarqTest:I | tail -1
  diff -r "$W/$1" "$W/back-$1" | head -5
  diff -r "$W/$1" "$W/back-$1" > /dev/null && echo "OK identical: $(ls "$W/$1" | wc -l) files"
}
for i in 1 2 3; do
  echo "-- 80 photos and two files, no dots"; round send "--ez nodots true"
  echo "-- 80 photos and two files"; round send
  echo "-- one 400 MB file, no dots"; round video "--ez nodots true"
  echo "-- one 400 MB file"; round video
done
echo "-- a whole library of 80 photos, there and back"
adb shell pm grant $APP android.permission.READ_MEDIA_IMAGES; adb shell pm grant $APP android.permission.READ_MEDIA_VIDEO; adb shell pm grant $APP android.permission.ACCESS_MEDIA_LOCATION
adb shell rm -rf /sdcard/Pictures/Barq /sdcard/Movies/Barq /sdcard/Download/Barq
adb shell am force-stop $APP
mkdir -p "$W/lib"; cp "$W"/send/*.png "$W/lib/"
adb shell am start -W -n $APP/.MainActivity --ez test true > /dev/null; sleep 4
timeout 200 $JAVA Peer phonemove 47811 "$W/lib" "$W/back-lib" 47900 | grep -v accepted
diff -r "$W/lib" "$W/back-lib" > /dev/null && echo "OK library identical: $(ls "$W/back-lib" | wc -l) files"
echo "dates in the gallery (must be 1500000000):"; adb shell content query --uri content://media/external/images/media --projection date_modified:datetaken:_display_name | grep photo_ | sed 's/.*date_modified=\([0-9]*\).*/\1/' | sort | uniq -c | head -4
echo "dates that came back:"; stat -c %Y "$W"/back-lib/* | sort | uniq -c | sort -rn | head -4
[ "$(stat -c %Y "$W"/back-lib/* | sort -u)" = 1500000000 ] && echo "OK dates kept there and back"
timeout 200 $JAVA Peer phonemove 47811 "$W/lib" "$W/back-lib2" 47900 once | grep -v accepted
N=$(adb shell content query --uri content://media/external/images/media --projection _display_name | grep -c photo_ || true)
echo "the same 80 sent once more: $N in the gallery"; [ "$N" = 80 ] && echo "OK nothing twice"
echo "remembered as sent: $(adb shell "run-as $APP sh -c 'cat files/moved-* | wc -l'")"
# What the drawing costs while a picture is moving.
adb shell am force-stop $APP
adb shell am start -W -n $APP/.MainActivity --es demo slowly > /dev/null
sleep 3; shoot moving; echo "drawing thread by thread, in % of one processor core:"; adb shell top -H -b -n 2 -d 4 -o TID,%CPU,CMD,ARGS | awk '/%CPU/{n++} n==2 && /mustafanabil/' | sort -k2 -rn | head -6 || true
echo "-- plain adb, for comparison"; adb push "$W/video/big.bin" /data/local/tmp/ 2>&1 | tail -1
sleep 1; shoot after-test

echo "== real start (the emulator has no Wi-Fi Direct at 5 GHz, so any clean screen is fine)"
adb shell am force-stop $APP
adb shell am start -W -n $APP/.MainActivity > /dev/null
sleep 25; shoot real-start

echo "== screenshots"
for lang in ar en; do
  adb shell cmd locale set-app-locales $APP --user 0 --locales $lang
  for s in permission code slow linked strike sending progress reveal tip done sent failed tips torn old oldcode oldtip news library moving moved movestopped; do
    [ $lang = en ] && [ $s != code ] && [ $s != linked ] && [ $s != library ] && [ $s != news ] && [ $s != moving ] && continue
    adb shell am force-stop $APP
    # The emulator's own home screen likes to hang, and its complaint covers Barq.
    adb shell am force-stop com.google.android.apps.nexuslauncher
    adb shell am start -W -n $APP/.MainActivity --es demo $s > /dev/null
    sleep 4; shoot "$lang-$s"
  done
done
for t in 0.2 0.3 0.5 0.66 0.8 1.0 1.3; do
  adb shell am force-stop $APP
  adb shell am start -W -n $APP/.MainActivity --es demo splash --ef at $t > /dev/null
  sleep 2; shoot "splash-$t"
done
adb shell am force-stop $APP
echo "ANDROID PASSED"
