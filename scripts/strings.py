#!/usr/bin/env python3
"""Checks that every user-facing string in the Swift code has an Arabic translation."""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
LIT = r'"((?:[^"\\]|\\.)*)"'
calls = re.compile(r'(?:\bText|\bButton|\bToggle|\bTextField|\bSection|\bShareLink|LabeledContent|ContentUnavailableView|navigationTitle|String\(localized:|\btitle:|\blabel:)\s*\(?\s*' + LIT)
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
have = set(re.findall(r'^' + LIT + r' = ', (root / "Barq/Resources/ar.lproj/Localizable.strings").read_text(), re.M))
missing = {k: v for k, v in keys.items() if k not in have}
for k, v in missing.items():
    print(f"missing in Arabic: {k!r} ({v})")
print(f"{len(keys)} strings, {len(missing)} missing, unused: {sorted(have - set(keys))}")
sys.exit(1 if missing else 0)
