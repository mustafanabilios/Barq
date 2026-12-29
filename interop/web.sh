#!/bin/bash
# The iPhone's browser server with the real computer page in real browsers, on a Mac.  web.sh <output folder>
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=en_US.UTF-8
OUT="$1"; mkdir -p "$OUT"
W="$(mktemp -d)"; trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$W"' EXIT
swiftc -O -swift-version 5 -suppress-warnings -o "$W/harness" Barq/Core/*.swift Barq/Engine/SendSession.swift Barq/Engine/ReceiveSession.swift Barq/Move/MoveSender.swift Barq/Move/MoveLedger.swift Barq/Web/HTTP.swift Barq/Web/ZipStream.swift Barq/Web/WebServer.swift interop/swift/main.swift
cp Barq/Resources/index.html "$W/"
python3 -m venv "$W/py" && "$W/py/bin/pip" -q install playwright && "$W/py/bin/playwright" install webkit > /dev/null
mkdir -p "$W/many" "$W/one"
dd if=/dev/urandom of="$W/many/video 4K.mov" bs=1048576 count=600 2>/dev/null
dd if=/dev/urandom of="$W/many/صورة.jpg" bs=1000 count=3457 2>/dev/null
: > "$W/many/empty.txt"
for i in $(seq 1 60); do dd if=/dev/urandom of="$W/many/IMG_$i.heic" bs=1024 count=$((40 + i * 30)) 2>/dev/null; done
dd if=/dev/urandom of="$W/one/film.mov" bs=1048576 count=1500 2>/dev/null
CODE=0
try() { # name, folder, browser, tests…
  local name="$1" files="$2" browser="$3"; shift 3
  "$W/harness" web "$W/$files" "$W/root-$name" all > "$W/$name.log" & local server=$!
  for _ in $(seq 50); do grep -q URL "$W/$name.log" && break; sleep 0.2; done
  read -r _ URL KEY < <(grep URL "$W/$name.log")
  LANDED="$W/root-$name/Received" "$W/py/bin/python" interop/web_test.py "${URL%/}" "$KEY" "$W/$files" "$OUT/$name" "$browser" "$@" || CODE=1
  kill $server; wait $server 2>/dev/null || true
}
echo "== the ZIP itself, with the Mac's own tools"
"$W/harness" web "$W/many" "$W/root-zip" all > "$W/zip.log" & SERVER=$!; sleep 1.5
read -r _ URL KEY < <(grep URL "$W/zip.log"); Q="k=$KEY&c=ci"
curl -s "${URL}api/state?$Q" > /dev/null; sleep 0.5
curl -s -o "$W/a.zip" -w '  %{speed_download} B/s\n' "${URL}api/zip/Barq.zip?$Q"
unzip -tq "$W/a.zip" || CODE=1
mkdir "$W/opened" && ditto -x -k "$W/a.zip" "$W/opened" && diff -r "$W/opened" "$W/many" > /dev/null && echo "  OK every file is the same" || CODE=1
head -c 123456789 "$W/a.zip" > "$W/b.zip"; curl -s -C - -o "$W/b.zip" "${URL}api/zip/Barq.zip?$Q"
cmp "$W/a.zip" "$W/b.zip" && echo "  OK goes on in the middle" || CODE=1
kill $SERVER; wait $SERVER 2>/dev/null || true
try chrome-many many chrome zip folder up
try chrome-one one chrome zip folder up
try webkit-many many webkit zip up
try webkit-one one webkit zip up
find "$OUT" -name "profile-*" -type d -prune -exec rm -rf {} +
exit $CODE
