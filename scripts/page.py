#!/usr/bin/env python3
"""Puts the texts into web/page.html and writes the page to both places it lives: inside the app, and on the website.
page.py check: only says whether both are up to date and every language is complete."""
import json, pathlib, sys
root = pathlib.Path(__file__).resolve().parent.parent
texts = json.loads((root / "web/texts.json").read_text())
used = {k for k in texts["en"]}
bad = [f"{lang}: {sorted(used - set(t))}" for lang, t in texts.items() if used - set(t)]
page = (root / "web/page.html").read_text()
missing = [k for k in used if f'"{k}"' not in page]
out = page.replace("/*TEXTS*/{}", json.dumps(texts, ensure_ascii=False, separators=(",", ":")))
places = [root / "Barq/Resources/index.html", root / "docs/pc/index.html"]
print("languages with missing texts:", bad or "none", "| texts nobody uses:", missing or "none")
if sys.argv[1:] == ["check"]:
    old = [str(p.relative_to(root)) for p in places if not p.exists() or p.read_text() != out]
    print("out of date:", old or "none")
    sys.exit(1 if old or bad else 0)
for p in places:
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(out)
