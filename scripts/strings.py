#!/usr/bin/env python3
"""Checks that every user-facing string in the Swift code is translated into every language."""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
LIT = r'"((?:[^"\\]|\\.)*)"'
calls = re.compile(r'(?:\bText|\bButton|\bToggle|\bTextField|\bSection|\bShareLink|\bLink|LabeledContent|ContentUnavailableView|navigationTitle|String\(localized:|\btitle:|\blabel:)\s*\(?\s*' + LIT)
# Our own small helpers: Tip("symbol", "title", "detail"), step(1, "text"), choice("text"), and ("symbol", "Name") pairs.
more = [re.compile(p) for p in (r'\bTip\(' + LIT + r',\s*' + LIT + r',\s*' + LIT, r'\bstep\(\d,\s*' + LIT, r'\bchoice\(' + LIT,
                                r'\bdetail:\s*' + LIT, r'\("[a-z.]+", ' + LIT + r'\)', r'\brow\(\d, ' + LIT + ', ' + LIT + ', ' + LIT, r'\?\s*' + LIT + r'\s*:\s*"Next"', r':\s*' + LIT + r'\) \{\n\s+if page')]
keys = {}
for path in sorted((root / "Barq").rglob("*.swift")):
    if path.name in ("OnboardingView.swift", "TipsView.swift", "WhatsNewView.swift"):
        for pattern in more:
            for m in pattern.finditer(path.read_text()):
                for key in m.groups():
                    if not re.fullmatch(r"[a-z0-9.]+", key):
                        keys.setdefault(key, path.name)
    if path.name == "Demo.swift":
        continue
    for m in calls.finditer(path.read_text()):
        key = m.group(1)
        if key.startswith("barq.") or not re.search(r"[A-Za-z]{2}", re.sub(r"\\\([^)]*\)", "", key)):
            continue
        # Interpolations become format specifiers in the lookup key.
        key = re.sub(r"\\\((?:[^()]|\([^()]*\))*\)", "%@", key)
        keys.setdefault(key, path.name)
spec = lambda s: sorted(re.sub(r"\d\$", "", x) for x in re.findall(r"%(?:\d\$)?[@d]", s))
bad = 0
for folder in sorted((root / "Barq/Resources").glob("*.lproj")):
    if folder.name == "en.lproj":
        continue
    have = dict(re.findall(r'^' + LIT + r' = ' + LIT + ';', (folder / "Localizable.strings").read_text(), re.M))
    missing = {k: v for k, v in keys.items() if k not in have}
    for k, v in missing.items():
        print(f"{folder.name}: missing {k!r} ({v})")
    wrong = [k for k, v in have.items() if spec(k) != spec(v)]
    print(f"{folder.name}: {len(have)} strings, {len(missing)} missing, wrong placeholders: {wrong}, unused: {sorted(set(have) - set(keys))}")
    bad += len(missing) + len(wrong)
version = re.search(r'MARKETING_VERSION: "([^"]+)"', (root / "project.yml").read_text()).group(1)
news = re.search(r'static let version = "([^"]+)"', (root / "Barq/UI/WhatsNewView.swift").read_text()).group(1)
if version != news:
    print(f"The What's New sheet is about {news}, but this is {version}: rewrite it")
    bad += 1
sys.exit(1 if bad else 0)
