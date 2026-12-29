# A download manager: eight parts at once, the last one first, one of them breaking in the middle.
import sys, json, threading, urllib.request, hashlib, time, random
url, key, path = sys.argv[1:4]; q = f"?k={key}&c=idm"
def get(p, h={}, data=None): return urllib.request.urlopen(urllib.request.Request(url + p + q, headers=h, data=data))
while json.load(get("/api/state"))["status"] != "approved": time.sleep(.3)
s = json.load(get("/api/state")); one = len(s["files"]) == 1
total = sum(f["size"] for f in s["files"]); where = "/api/file/" + s["files"][0]["id"] if one else "/api/zip/Barq.zip"
get("/api/begin", data=json.dumps({"files": len(s["files"]), "bytes": total}).encode()).read()
size = int(get(where, {"Range": "bytes=0-0"}).headers["Content-Range"].split("/")[1]); step = size // 8 + 1; out = [None] * 8; early = []
def part(i):
    a, b = i * step, min(size, (i + 1) * step) - 1; d = b""
    while a + len(d) <= b:
        r = get(where, {"Range": f"bytes={a + len(d)}-{b}"})
        want = 5_000_000 if i == 3 and not d else -1
        d += r.read(want); r.close()
    out[i] = d
part(7); st = json.load(get("/api/state")); early.append((st["delivered"], round(st["sent"] / total, 3)))
ts = [threading.Thread(target=part, args=(i,)) for i in range(7)]; [t.start() for t in ts]; [t.join() for t in ts]
time.sleep(.2); st = json.load(get("/api/state"))
print("after the last eighth:", early[0], "| at the end:", (st["delivered"], st["sent"] / total), "| bytes", sum(map(len, out)) == size)
if one: print("same file:", hashlib.md5(b"".join(out)).hexdigest() == hashlib.md5(open(path, "rb").read()).hexdigest())
else:
    import zipfile, io; print("ZIP:", zipfile.ZipFile(io.BytesIO(b"".join(out))).testzip())
