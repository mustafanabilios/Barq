#!/bin/bash
# iPhone engine against Android engine over loopback: every file must arrive identical.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=en_US.UTF-8
W="$(mktemp -d)"; trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$W"' EXIT
JAVA="java -Dsun.jnu.encoding=UTF-8 -Dfile.encoding=UTF-8 -cp $W/classes"

echo "== build"
mkdir -p "$W/classes"
javac -d "$W/classes" android/app/src/main/java/com/mustafanabil/barq/engine/*.java $(find interop/java -name "*.java")
swiftc -O -swift-version 5 -suppress-warnings -o "$W/harness" Barq/Core/*.swift Barq/Engine/SendSession.swift Barq/Engine/ReceiveSession.swift Barq/Move/MoveSender.swift Barq/Move/MoveLedger.swift Barq/Web/HTTP.swift Barq/Web/ZipStream.swift Barq/Web/WebServer.swift interop/swift/main.swift

echo "== test files"
mkdir -p "$W/big" "$W/many"
dd if=/dev/urandom of="$W/big/video 4K.mov" bs=1048576 count=900 2>/dev/null
dd if=/dev/urandom of="$W/big/صورة.jpg" bs=1000 count=3457 2>/dev/null
: > "$W/big/empty.txt"; printf x > "$W/big/one.bin"
for i in $(seq 1 400); do dd if=/dev/urandom of="$W/many/IMG_$i.heic" bs=1024 count=$((40 + i * 3)) 2>/dev/null; done

# A busy test machine needs a while to start Java.
JAVA_UP() { for _ in $(seq 100); do nc -z 127.0.0.1 "$1" 2>/dev/null && return; sleep 0.2; done; }

same() { diff -r "$1" "$2" > /dev/null && echo "  OK identical: $(ls "$1" | wc -l | tr -d ' ') files"; }

echo "== iPhone -> Android, then Android -> iPhone (big files)"
$JAVA Peer serve 47811 "$W/j1" "$W/big" & JAVA_UP 47811
"$W/harness" full 47811 "$W/big" "$W/s1"; wait || true
same "$W/big" "$W/j1"; same "$W/big" "$W/s1/Received"

echo "== iPhone -> Android, then Android -> iPhone (400 photos)"
$JAVA Peer serve 47812 "$W/j2" "$W/many" & JAVA_UP 47812
"$W/harness" full 47812 "$W/many" "$W/s2"; wait || true
same "$W/many" "$W/j2"; same "$W/many" "$W/s2/Received"

echo "== iPhone -> Android while the link is cut twice"
$JAVA Peer serve 47813 "$W/j3" & JAVA_UP 47813; $JAVA ChaosProxy 47814 127.0.0.1 47813 900 1150 2600 > "$W/proxy.log" & sleep 1
"$W/harness" send 47814 "$W/big" "$W/s3"; cat "$W/proxy.log"
same "$W/big" "$W/j3"

echo "== Android -> iPhone while the link is cut twice"
"$W/harness" receive "$W/s4" > "$W/recv.log" & sleep 1
PORT=$(awk '/PORT/{print $2}' "$W/recv.log")
$JAVA ChaosProxy 47815 127.0.0.1 "$PORT" 900 1150 2600 > "$W/proxy2.log" & sleep 1
$JAVA Peer push 47815 "$W/big"; sleep 2; cat "$W/proxy2.log"; grep -v PORT "$W/recv.log"
same "$W/big" "$W/s4/Received"

echo "== a whole library, iPhone -> Android"
$JAVA Peer serve 47816 "$W/j8" & JAVA_UP 47816
"$W/harness" move 47816 "$W/many" "$W/s8"
same "$W/many" "$W/j8"
[ "$(stat -f %m "$W/j8/IMG_7.heic")" = 1500000000 ] && echo "  OK dates kept"

echo "== a whole library, Android -> iPhone while the link is cut twice"
"$W/harness" receive "$W/s9" > "$W/recv9.log" & sleep 1
PORT=$(awk '/PORT/{print $2}' "$W/recv9.log")
$JAVA ChaosProxy 47817 127.0.0.1 "$PORT" 300 900 1600 > "$W/proxy9.log" & sleep 1
$JAVA Peer pushmove 47817 "$W/many"; sleep 2; cat "$W/proxy9.log"; grep -v PORT "$W/recv9.log" | tail -4
same "$W/many" "$W/s9/Received"
[ "$(stat -f %m "$W/s9/Received/IMG_7.heic")" = 1500000000 ] && echo "  OK dates kept"

echo "== the same library once more: nothing may be there twice"
"$W/harness" receive "$W/s9" > "$W/recv9b.log" & sleep 1
$JAVA Peer pushmove "$(awk '/PORT/{print $2}' "$W/recv9b.log")" "$W/many"; sleep 2; grep -v PORT "$W/recv9b.log" | tail -2
same "$W/many" "$W/s9/Received"

echo "== iPhone -> iPhone"
"$W/harness" self "$W/big" "$W/s5"
same "$W/big" "$W/s5/Received"

echo "== iPhone -> iPhone, the sender is stopped for 75 seconds in the middle"
"$W/harness" receive "$W/s10" > "$W/recv10.log" & sleep 1
$JAVA ChaosProxy 47818 127.0.0.1 "$(awk '/PORT/{print $2}' "$W/recv10.log")" 900 > /dev/null & sleep 1
"$W/harness" send 47818 "$W/big" "$W/s10b" & SENDER=$!; sleep 0.25; kill -STOP $SENDER; sleep 75; kill -CONT $SENDER; wait $SENDER; sleep 2
grep -v PORT "$W/recv10.log"
same "$W/big" "$W/s10/Received"

echo "== sleeping receiver, lost question, stopping early"
"$W/harness" awkward "$W/s7"

echo "== browser server"
"$W/harness" web "$W/big" "$W/s6" > "$W/web.log" & sleep 1
read -r _ URL KEY < <(grep URL "$W/web.log"); ID=$(awk '/FILE/{print $2}' "$W/web.log")
Q="k=$KEY&c=ci"
curl -s "${URL}api/state?$Q" > /dev/null; sleep 0.5
curl -s -o "$W/dl" -w '  download %{speed_download} B/s\n' "${URL}api/file/$ID?$Q"
cmp "$W/dl" "$W/big/video 4K.mov" && echo "  OK identical"
UP=$(curl -s -X POST "${URL}api/upload?$Q" -d "{\"files\":[{\"name\":\"up.mov\",\"size\":$(stat -f %z "$W/big/video 4K.mov")}]}" | sed 's/.*\["\([^"]*\)"\].*/\1/')
curl -s -X PUT -H 'Expect:' -o /dev/null -w '  upload %{speed_upload} B/s\n' -T "$W/big/video 4K.mov" "${URL}api/upload/$UP?$Q&offset=0"
curl -s -X POST "${URL}api/upload/$UP/done?$Q" > /dev/null
# It is saved behind the browser's back.
for _ in $(seq 100); do curl -s "${URL}api/state?$Q" | grep -q '"saving":0' && break; sleep 0.1; done
cmp "$W/s6/Received/up.mov" "$W/big/video 4K.mov" && echo "  OK identical"
echo "INTEROP PASSED"
