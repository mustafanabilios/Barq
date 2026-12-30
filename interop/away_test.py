#!/usr/bin/env python3
"""The iPhone's server stops in the middle, as if somebody left Barq and iOS stopped it, and goes on later.
away_test.py <address> <key> <folder with one or more files> <process of the server> <seconds away> <output folder> [zip folder up]
Nobody may have to start again, and the page must say what to do."""
import hashlib, os, pathlib, signal, sys, time, zipfile
from playwright.sync_api import sync_playwright

address, key, source, pid, away, out = sys.argv[1:7]
source, pid, away, out = pathlib.Path(source), int(pid), float(away), pathlib.Path(out)
tests = sys.argv[7:] or ["zip", "folder", "up"]
out.mkdir(parents=True, exist_ok=True)
want = {p.name: p for p in source.iterdir()}
SITE = "https://mustafanabilios.github.io/Barq/pc/"
site_file = pathlib.Path(__file__).resolve().parent.parent / "docs/pc/index.html"
failed = []
def check(name, ok, more=""):
    print(("  OK " if ok else "  WRONG ") + name, more, flush=True)
    if not ok: failed.append(name)
def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while b := f.read(1 << 22): h.update(b)
    return h.hexdigest()

with sync_playwright() as p:
    c = p.chromium.launch_persistent_context(str(out / f"profile-{int(time.time())}"), executable_path=os.environ.get("CHROME"), channel=None if os.environ.get("CHROME") else "chrome",
        headless=True, accept_downloads=True, viewport={"width": 1280, "height": 860}, locale=os.environ.get("PAGE_LANG", "en-US"),
        args=["--no-sandbox", "--ip-address-space-overrides=" + address.split("//")[1] + "=local"])
    for n in ("local-network-access", "local-network"):
        try: c.grant_permissions([n], origin="https://mustafanabilios.github.io")
        except Exception: pass
    page = c.new_page()

    def stop_in_the_middle(pct, note, name):
        page.wait_for_function(f"parseInt(document.getElementById('{pct}').textContent) >= 2", timeout=60000)
        os.kill(pid, signal.SIGSTOP); began = time.time()
        time.sleep(1); before = page.inner_text("#" + pct)
        said = None
        while time.time() - began < away:
            time.sleep(0.5)
            text = page.inner_text("#" + note)
            if "Open Barq" in text and said is None: said = time.time() - began; page.screenshot(path=str(out / f"{name}-away.png"))
        after = page.inner_text("#" + pct)
        os.kill(pid, signal.SIGCONT)
        check(f"{name}: the page says what to do", said is not None, f"after {said or -1:.0f} s, stopped at {before}, still {after}")
        return time.time()

    def opened():
        page.goto(f"{address}/?k={key}"); page.wait_for_selector("#main:not(.hidden)", timeout=30000); page.wait_for_function("window.barqLink > 0", timeout=20000)

    if "zip" in tests:
        opened()
        with page.expect_download(timeout=60000) as d: page.click("#save")
        back = stop_in_the_middle("pct", "note", "download")
        path = d.value.path(); page.wait_for_selector("#saved:not(.hidden)", timeout=60000)
        if len(want) > 1:
            z = zipfile.ZipFile(path); same = z.testzip() is None and all(hashlib.sha256(z.read(n)).hexdigest() == sha(f) for n, f in want.items())
        else: same = sha(path) == sha(next(iter(want.values())))
        check("download: goes on by itself and is whole", same, f"done {time.time() - back:.0f} s after coming back")
    if "folder" in tests:
        opened()
        c.route(SITE + "**", lambda r: r.fulfill(path=str(site_file), content_type="text/html"))
        page.click("#other"); page.wait_for_url(SITE + "*", timeout=20000); c.unroute_all()
        page.wait_for_selector("#main:not(.hidden)", timeout=30000); page.wait_for_function("window.barqLink > 0", timeout=20000)
        page.evaluate("window.showDirectoryPicker = async () => (await navigator.storage.getDirectory()).getDirectoryHandle('Photos', {create: true})")
        page.click("#save"); back = stop_in_the_middle("pct", "note", "folder")
        page.wait_for_selector("#saved:not(.hidden)", timeout=120000)
        sizes = page.evaluate("""async () => { const d = await (await navigator.storage.getDirectory()).getDirectoryHandle('Photos'), r = {};
            for await (const [n, h] of d) { const f = await h.getFile(); let x = 0; const s = f.stream().getReader(); for (;;) { const v = await s.read(); if (v.done) break; for (let i = 0; i < v.value.length; i += 997) x = (x * 31 + v.value[i]) >>> 0; } r[n] = f.size; } return r; }""")
        check("folder: goes on by itself", sizes == {n: f.stat().st_size for n, f in want.items()}, f"done {time.time() - back:.0f} s after coming back")
    if "up" in tests:
        opened(); page.set_input_files("#picker", [str(f) for f in want.values()])
        back = stop_in_the_middle("upPct", "upNote", "up"); page.wait_for_selector("#upDone:not(.hidden)", timeout=120000)
        landed = pathlib.Path(os.environ["LANDED"])
        check("up: goes on by itself and is whole", all(sha(landed / n) == sha(f) for n, f in want.items()), f"done {time.time() - back:.0f} s after coming back")
    c.close()
print("AWAY TEST", "FAILED: " + ", ".join(failed) if failed else "PASSED")
sys.exit(1 if failed else 0)
