#!/usr/bin/env python3
"""Fills in the App Store page from store/: texts, screenshots and review notes in every language.

It never submits the app for review. Texts for the languages in store/listing.json are replaced,
and so are the screenshots of those languages, but only when they differ from store/screenshots.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID
Usage: appstore.py [--check]   --check only validates the files and changes nothing
"""
import hashlib
import json
import os
import pathlib
import re
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
STORE = ROOT / "store"
LISTING = json.loads((STORE / "listing.json").read_text())
VERSION = re.search(r'MARKETING_VERSION: "([^"]+)"', (ROOT / "project.yml").read_text()).group(1)


def site(locale, page=""):
    """Barq's place on the website of all his apps. The site speaks English and Arabic."""
    return "https://mnapp.pages.dev/" + ("ar/" if locale.startswith("ar") else "") + "barq" + page

LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promotionalText": 170, "description": 4000, "whatsNew": 4000}
SETS = {"APP_IPHONE_67": ("6.9", (1320, 2868)), "APP_IPHONE_61": ("6.3", (1206, 2622))}
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
API = "https://api.appstoreconnect.apple.com"
problems = []


def shots(locale, folder):
    return sorted((STORE / "screenshots" / locale / folder).glob("*.jpg"))


def jpeg_size(path):
    data = path.read_bytes()
    i = 2
    while i < len(data):
        marker, length = data[i + 1], struct.unpack(">H", data[i + 2:i + 4])[0]
        if 0xC0 <= marker <= 0xC2:
            h, w = struct.unpack(">HH", data[i + 5:i + 9])
            return w, h
        i += 2 + length
    raise ValueError(path)


def check():
    bad = []
    for locale, text in LISTING.items():
        for field, limit in LIMITS.items():
            if not 0 < len(text[field]) <= limit:
                bad.append(f"{locale} {field}: {len(text[field])} characters, limit {limit}")
        for folder, size in SETS.values():
            files = shots(locale, folder)
            if not 1 <= len(files) <= 10:
                bad.append(f"{locale} {folder}: {len(files)} screenshots")
            bad += [f"{f}: {jpeg_size(f)}" for f in files if jpeg_size(f) != size]
    print("\n".join(bad) or f"Listing is valid: {len(LISTING)} languages, version {VERSION}")
    return not bad


class ApiError(Exception):
    pass


def private_key():
    raw = os.environ["ASC_PRIVATE_KEY"].replace("\r\n", "\n").replace("\r", "\n").replace("\\n", "\n").strip()
    m = re.search(r"-----BEGIN ([A-Z ]*PRIVATE KEY)-----(.*)-----END \1-----", raw, re.S)
    if not m:
        sys.exit("::error::ASC_PRIVATE_KEY is not a PEM private key")
    body = re.sub(r"\s+", "", m.group(2))
    return f"-----BEGIN {m.group(1)}-----\n" + "\n".join(body[i:i + 64] for i in range(0, len(body), 64)) + f"\n-----END {m.group(1)}-----\n"


def token():
    import jwt
    if time.time() - token.made > 900:
        token.made = int(time.time())
        token.value = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": token.made, "exp": token.made + 1100, "aud": "appstoreconnect-v1"},
                                 private_key(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})
    return token.value


token.made, token.value = 0, ""


def api(method, path, body=None, **params):
    url = path if path.startswith("http") else API + path
    if params:
        url += "?" + urllib.parse.urlencode({k.replace("__", "[") + ("]" if "__" in k else ""): v for k, v in params.items()})
    for attempt in range(4):
        req = urllib.request.Request(url, method=method, data=None if body is None else json.dumps(body).encode())
        req.add_header("Authorization", "Bearer " + token())
        req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")
            if (e.code == 429 or e.code >= 500) and attempt < 3:
                time.sleep(5 * (attempt + 1))
                continue
            try:
                detail = "; ".join(x.get("detail") or x.get("title", "") for x in json.loads(detail)["errors"])
            except (ValueError, KeyError):
                pass
            raise ApiError(f"{method} {path.split('?')[0]} ({e.code}): {detail[:500]}")


def everything(path, **params):
    out, page = [], api("GET", path, limit=50, **params)
    while True:
        out += page.get("data", [])
        following = page.get("links", {}).get("next")
        if not following:
            return out
        page = api("GET", following)


def attempt(what, action):
    """One failed field shouldn't stop the rest. Everything that failed is listed at the end."""
    try:
        return action()
    except ApiError as e:
        problems.append(f"{what}: {e}")
        print(f"::warning::{what}: {e}")


def state(item):
    a = item["attributes"]
    return a.get("appVersionState") or a.get("appStoreState") or a.get("state")


def upsert(kind, parent_kind, parent_id, existing, locale, attributes):
    """Creates or updates the texts of one language."""
    found = next((x for x in existing if x["attributes"]["locale"] == locale), None)
    if found:
        return api("PATCH", f"/v1/{kind}/{found['id']}", {"data": {"type": kind, "id": found["id"], "attributes": attributes}})["data"]
    singular = parent_kind[:-1]
    return api("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"locale": locale, **attributes},
               "relationships": {singular: {"data": {"type": parent_kind, "id": parent_id}}}}})["data"]


def upload_shots(localization, locale):
    sets = everything(f"/v1/appStoreVersionLocalizations/{localization}/appScreenshotSets")
    for display, (folder, _) in SETS.items():
        files = shots(locale, folder)
        sums = [hashlib.md5(f.read_bytes()).hexdigest() for f in files]
        group = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == display), None)
        if group is None:
            group = api("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
                        "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": localization}}}}})["data"]
        old = everything(f"/v1/appScreenshotSets/{group['id']}/appScreenshots")
        if [o["attributes"].get("sourceFileChecksum") for o in old] == sums:
            print(f"  {display}: already up to date")
            continue
        for o in old:
            api("DELETE", f"/v1/appScreenshots/{o['id']}")
        ids = []
        for f, checksum in zip(files, sums):
            data = f.read_bytes()
            shot = api("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": f.name, "fileSize": len(data)},
                       "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": group["id"]}}}}})["data"]
            for op in shot["attributes"]["uploadOperations"]:
                req = urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]])
                for h in op["requestHeaders"]:
                    req.add_header(h["name"], h["value"])
                try:
                    urllib.request.urlopen(req, timeout=120).read()
                except urllib.error.URLError as e:
                    raise ApiError(f"uploading {f.name}: {e}")
            api("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}})
            ids.append(shot["id"])
        api("PATCH", f"/v1/appScreenshotSets/{group['id']}/relationships/appScreenshots", {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
        print(f"  {display}: {len(ids)} screenshots")


def only_from_main():
    """Other branches hold the next version. Their number and texts must not land on the page that is with Apple now."""
    if os.environ.get("SAME_AS_MAIN") == "yes":   # the workflow has compared this commit with main
        return
    if os.environ.get("GITHUB_REF", "refs/heads/main") != "refs/heads/main":
        sys.exit("::error::Run this from main. This branch holds the next version.")


def main():
    if len((STORE / "review_notes.txt").read_text().strip()) > 3950:
        sys.exit("::error::store/review_notes.txt is too long, Apple takes 4000 characters")
    if not check():
        sys.exit("::error::Fix the listing first")
    if "--check" in sys.argv:
        return
    only_from_main()
    bundle = os.environ["BUNDLE_ID"]
    app = next((a for a in api("GET", "/v1/apps", filter__bundleId=bundle)["data"] if a["attributes"]["bundleId"] == bundle), None)
    if app is None:
        sys.exit(f"::error::No app uses {bundle}")
    print("App:", app["attributes"]["name"])

    versions = [v for v in everything(f"/v1/apps/{app['id']}/appStoreVersions") if v["attributes"]["platform"] == "IOS"]
    version = next((v for v in versions if state(v) in EDITABLE), None)
    first = all(state(v) in EDITABLE for v in versions)
    if version is None:
        version = api("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": VERSION},
                      "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})["data"]
    vid = version["id"]
    attempt("version number and copyright", lambda: api("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid,
            "attributes": {"versionString": VERSION, "copyright": "2026 Mustafa Nabil"}}}))

    infos = api("GET", f"/v1/apps/{app['id']}/appInfos")["data"]
    info = next((i for i in infos if state(i) in EDITABLE), None)
    if info is None:
        problems.append("Name, subtitle and privacy link: the app information can't be edited right now")
    else:
        attempt("category", lambda: api("PATCH", f"/v1/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"], "relationships": {
            "primaryCategory": {"data": {"type": "appCategories", "id": "UTILITIES"}},
            "secondaryCategory": {"data": {"type": "appCategories", "id": "PRODUCTIVITY"}}}}}))
        info_texts = everything(f"/v1/appInfos/{info['id']}/appInfoLocalizations")
    version_texts = everything(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")

    for locale, text in LISTING.items():
        print(locale)
        if info is not None:
            attempt(f"{locale} name and subtitle", lambda: upsert("appInfoLocalizations", "appInfos", info["id"], info_texts, locale, {
                "name": text["name"], "subtitle": text["subtitle"], "privacyPolicyUrl": site(locale, "/privacy")}))
        fields = {"description": text["description"], "keywords": text["keywords"], "promotionalText": text["promotionalText"],
                  "supportUrl": site(locale, "/support"), "marketingUrl": site(locale)}
        if not first:   # Apple refuses this one on an app that has never been on the store.
            fields["whatsNew"] = text["whatsNew"]
        # Creating a name above can create this language's version texts too, so look again before writing.
        version_texts = everything(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")
        done = attempt(f"{locale} description", lambda: upsert("appStoreVersionLocalizations", "appStoreVersions", vid, version_texts, locale, fields))
        if done:
            attempt(f"{locale} screenshots", lambda: upload_shots(done["id"], locale))

    notes = (STORE / "review_notes.txt").read_text().strip()

    def review_notes():
        try:
            detail = api("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
        except ApiError:
            detail = None
        attributes = {"notes": notes, "demoAccountRequired": False}
        if detail:
            api("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attributes}})
        else:
            api("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attributes,
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    attempt("review notes", review_notes)

    def newest_build():
        builds = [b for b in api("GET", "/v1/builds", filter__app=app["id"], sort="-uploadedDate", limit=10, **{"filter__preReleaseVersion.version": VERSION})["data"]
                  if b["attributes"].get("processingState") == "VALID"]
        if not builds:
            raise ApiError(f"no processed build of {VERSION} yet")
        api("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": builds[0]["id"]}})
        print("Build:", builds[0]["attributes"]["version"])
    attempt("choosing the build", newest_build)

    print("\nFirst version" if first else "\nUpdate", VERSION, "is filled in. It has not been submitted.")
    if problems:
        print("\nNot filled in:")
        print("\n".join("- " + p for p in problems))
        sys.exit(1)


if __name__ == "__main__":
    main()
