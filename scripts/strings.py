#!/usr/bin/env python3
"""Checks that every user-facing string in the Swift code is translated into every language."""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
LIT = r'"((?:[^"\\]|\\.)*)"'
calls = re.compile(r'(?:\bText|\bButton|\bToggle|\bTextField|\bSection|\bShareLink|\bLink|LabeledContent|ContentUnavailableView|navigationTitle|String\(localized:|\btitle:|\blabel:)\s*\(?\s*' + LIT)
keys = {}
for path in sorted((root / "Barq").rglob("*.swift")):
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
sys.exit(1 if bad else 0)
