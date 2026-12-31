#!/usr/bin/env python3
"""The computer page in a real browser against a running server (the iPhone's own, or a stand-in).
web_test.py <http address with the port> <key> <folder with the files it offers> <output folder> <browser: chrome|webkit|firefox> [tests…]
Tests: zip one folder up look"""
import hashlib, json, os, pathlib, sys, time, zipfile
from playwright.sync_api import sync_playwright

address, key, source, out, browser = sys.argv[1:6]
tests = sys.argv[6:] or ["zip", "folder", "up"]
source, out = pathlib.Path(source), pathlib.Path(out); out.mkdir(parents=True, exist_ok=True)
SITE = "https://mnapp.pages.dev/barq/connect"
page_file = pathlib.Path(__file__).resolve().parent.parent / "docs/pc/index.html"
want = {p.name: p for p in source.iterdir() if not p.name.startswith(".")}
total = sum(p.stat().st_size for p in want.values())
failed = []

def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while b := f.read(1 << 22): h.update(b)
    return h.hexdigest()

def check(name, ok, more=""):
    print(("  OK " if ok else "  WRONG ") + name, more, flush=True)
    if not ok: failed.append(name)

with sync_playwright() as p:
    profile = out / f"profile-{browser}-{int(time.time())}"
    options = dict(headless=True, accept_downloads=True, viewport={"width": 1280, "height": 860}, locale=os.environ.get("PAGE_LANG", "en-US"), color_scheme=os.environ.get("SCHEME", "light"))
    if browser == "chrome":
        c = p.chromium.launch_persistent_context(str(profile), executable_path=os.environ.get("CHROME"), channel=None if os.environ.get("CHROME") else "chrome", 
            # The server is on this machine, but the page should see it as a device in the same network.
            args=["--no-sandbox", "--ip-address-space-overrides=" + address.split("//")[1] + "=local"], **options)
        for n in ("local-network-access", "local-network"):
            try: c.grant_permissions([n], origin="https://mnapp.pages.dev")
            except Exception: pass
    else:
        c = getattr(p, browser).launch_persistent_context(str(profile), **options)
    page = c.new_page()
    page.on("console", lambda m: print("   page says:", m.text[:300]) if m.type in ("error", "warning") and "Mixed Content" not in m.text else None)
    page.on("pageerror", lambda e: check("no error in the page", False, str(e)[:300]))

    def opened(where):
        page.goto(where)
        page.wait_for_selector("#main:not(.hidden)", timeout=30000)
        page.wait_for_function("window.barqLink > 0", timeout=20000)

    def shot(name): page.screenshot(path=str(out / f"{browser}-{name}.png"))

    print(f"== {browser} {c.browser.version if c.browser else page.evaluate('navigator.userAgent')}")
    if "zip" in tests:
        opened(f"{address}/?k={key}")
        print("  way between them: %.0f MB/s" % (page.evaluate("barqLink") / 1e6)); shot("1-ready")
        t = time.time()
        with page.expect_download(timeout=300000) as d: page.click("#save")
        try: page.wait_for_function("parseInt(document.getElementById('pct').textContent) > 3", timeout=5000); shot("2-moving")
        except Exception: pass
        path = d.value.path(); took = time.time() - t
        page.wait_for_selector("#saved:not(.hidden)", timeout=30000); shot("3-saved")
        check("the page noticed the end", True)
        if len(want) > 1:
            z = zipfile.ZipFile(path); bad = z.testzip()
            same = all(hashlib.sha256(z.read(n)).hexdigest() == sha(f) for n, f in want.items() if n in z.namelist())
            check("ZIP", bad is None and same and len(z.namelist()) == len(want), f"{len(z.namelist())} files, {total / took / 1e6:.0f} MB/s, named {d.value.suggested_filename}")
        else:
            check("one file", sha(path) == sha(next(iter(want.values()))), f"{total / took / 1e6:.0f} MB/s, named {d.value.suggested_filename}")

    if "folder" in tests and browser == "chrome":
        page.goto(f"{address}/?k={key}"); page.wait_for_selector("#main:not(.hidden)", timeout=30000)
        check("offers the folder", page.is_visible("#other"))
        # Only while the page itself loads: a watched request is a slow request.
        # SITE_DIR=<website>/public/barq: the split page that is really on the website.
        real = os.environ.get("SITE_DIR")
        c.route(SITE + "**", lambda r: r.fulfill(path=f"{real}/connect.js", content_type="text/javascript") if r.request.url.endswith(".js")
                else r.fulfill(path=f"{real}/connect.html" if real else str(page_file), content_type="text/html"))
        page.click("#other"); page.wait_for_url(SITE + "*", timeout=20000)
        c.unroute_all()
        page.wait_for_selector("#main:not(.hidden)", timeout=30000); page.wait_for_function("window.barqLink > 0", timeout=20000)
        print("  way between them, from the website: %.0f MB/s" % (page.evaluate("barqLink") / 1e6)); shot("4-website")
        page.evaluate("window.showDirectoryPicker = async () => { const d = await navigator.storage.getDirectory(); return d.getDirectoryHandle('Photos', {create: true}); }")
        page.click("#save")
        try: page.wait_for_function("parseInt(document.getElementById('pct').textContent) > 3", timeout=5000); shot("5-folder")
        except Exception: pass
        page.wait_for_selector("#saved:not(.hidden)", timeout=300000); shot("6-folder-saved")
        got = page.evaluate("""async () => { const d = await (await navigator.storage.getDirectory()).getDirectoryHandle('Photos'), r = {};
            for await (const [n, h] of d) { const f = await h.getFile(); r[n] = f.size > 1e9 ? 'size ' + f.size : Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', await f.arrayBuffer())), b => b.toString(16).padStart(2, '0')).join(''); } return r; }""")
        right = {n: (f"size {f.stat().st_size}" if f.stat().st_size > 1e9 else sha(f)) for n, f in want.items()}
        check("folder", got == right, f"{len(got)} files, {page.evaluate('barqSpeed') / 1e6:.0f} MB/s")

    if "up" in tests:
        opened(f"{address}/?k={key}")
        page.set_input_files("#picker", [str(f) for f in want.values()])
        try: page.wait_for_function("parseInt(document.getElementById('upPct').textContent) > 3", timeout=5000); shot("7-up")
        except Exception: pass
        page.wait_for_selector("#upDone:not(.hidden)", timeout=300000); shot("8-up-done")
        landed = os.environ.get("LANDED")
        if landed:
            check("computer to iPhone", all((pathlib.Path(landed) / n).exists() and sha(pathlib.Path(landed) / n) == sha(f) for n, f in want.items()), f"{page.evaluate('barqUp') / 1e6:.0f} MB/s")

    if "look" in tests:
        opened(f"{address}/?k={key}"); shot("look-" + os.environ.get("PAGE_LANG", "en"))
    c.close()
print("WEB TEST", "FAILED: " + ", ".join(failed) if failed else f"PASSED ({browser})")
sys.exit(1 if failed else 0)
