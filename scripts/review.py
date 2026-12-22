#!/usr/bin/env python3
"""The last step before App Review.

review.py status   reads what App Store Connect has and lists what is missing. Changes nothing.
review.py images   uploads the product page header and search images from store/creative.
review.py submit   checks everything, and sends the version to App Review only if nothing is missing.
"""
import json
import os
import sys
import time
import urllib.request

import appstore as store
from appstore import ApiError, api, everything, state

LOCALES = list(store.LISTING)
KINDS = {"PRODUCT_PAGE_HEADER": "header.jpg", "SEARCH": "search.jpg"}


def find():
    bundle = os.environ["BUNDLE_ID"]
    app = next(a for a in api("GET", "/v1/apps", filter__bundleId=bundle)["data"] if a["attributes"]["bundleId"] == bundle)
    versions = [v for v in everything(f"/v1/apps/{app['id']}/appStoreVersions") if v["attributes"]["platform"] == "IOS"]
    version = next((v for v in versions if v["attributes"]["versionString"] == store.VERSION), None)
    if version is None:
        sys.exit(f"::error::There is no version {store.VERSION}")
    return app, version


def related(path):
    try:
        return api("GET", path).get("data")
    except ApiError as e:
        if "(404)" in str(e):
            return None
        raise


def status(app, version):
    """Prints the state and returns what still blocks a submission. Never prints contact details: the log is public."""
    missing = []
    vid = version["id"]

    def need(ok, text):
        print(("ok       " if ok else "MISSING  ") + text)
        if not ok:
            missing.append(text)

    print(f"{app['attributes']['name']} {version['attributes']['versionString']}: {state(version)}, release: {version['attributes'].get('releaseType')}")
    need(state(version) in store.EDITABLE, "version can be submitted")
    need(bool(version["attributes"].get("copyright")), "copyright")
    need(bool(app["attributes"].get("contentRightsDeclaration")), "content rights (App Information > Content Rights)")

    build = related(f"/v1/appStoreVersions/{vid}/build")
    need(bool(build), "build chosen")
    if build:
        a = build["attributes"]
        print(f"         build {a['version']}, {a['processingState']}, uses non-exempt encryption: {a.get('usesNonExemptEncryption')}")
        need(a["processingState"] == "VALID" and not a.get("expired"), "build is processed")
        need(a.get("usesNonExemptEncryption") is not None, "export compliance answered")

    info = next((i for i in api("GET", f"/v1/apps/{app['id']}/appInfos")["data"] if state(i) in store.EDITABLE), None)
    need(info is not None, "app information")
    if info:
        need(bool(related(f"/v1/appInfos/{info['id']}/primaryCategory")), "category")
        texts = {t["attributes"]["locale"]: t["attributes"] for t in everything(f"/v1/appInfos/{info['id']}/appInfoLocalizations")}
        for l in LOCALES:
            t = texts.get(l, {})
            same = t.get("name") == store.LISTING[l]["name"] and t.get("subtitle") == store.LISTING[l]["subtitle"] and t.get("privacyPolicyUrl")
            need(bool(same), f"{l}: name, subtitle, privacy link")
        extra = set(texts) - set(LOCALES)
        if extra:
            print("         other languages on the page:", sorted(extra))
        rating = related(f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
        empty = [k for k, v in (rating or {"attributes": {}})["attributes"].items() if v is None]
        optional = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl", "gamblingAndContests"}
        need(bool(rating) and not set(empty) - optional, f"age rating answered (App Information > Age Ratings), empty: {sorted(set(empty) - optional)}")

    for t in everything(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations"):
        l, a = t["attributes"]["locale"], t["attributes"]
        need(all(a.get(k) for k in ("description", "keywords", "supportUrl")), f"{l}: description, keywords, support link")
        for group in everything(f"/v1/appStoreVersionLocalizations/{t['id']}/appScreenshotSets"):
            states = [(s["attributes"].get("assetDeliveryState") or {}).get("state") for s in everything(f"/v1/appScreenshotSets/{group['id']}/appScreenshots")]
            need(bool(states) and set(states) == {"COMPLETE"}, f"{l}: {group['attributes']['screenshotDisplayType']}, {len(states)} screenshots {'' if set(states) == {'COMPLETE'} else states}")

    detail = related(f"/v1/appStoreVersions/{vid}/appStoreReviewDetail")
    a = detail["attributes"] if detail else {}
    for field, label in (("contactFirstName", "first name"), ("contactLastName", "last name"), ("contactPhone", "phone"), ("contactEmail", "email")):
        need(bool(a.get(field)), f"review contact: {label}")
    need(bool(a.get("notes")), "review notes")

    schedule = related(f"/v1/apps/{app['id']}/appPriceSchedule")
    prices = []
    if schedule:
        prices = api("GET", f"/v1/appPriceSchedules/{schedule['id']}/manualPrices", include="appPricePoint", limit=5).get("included", [])
    need(bool(prices), "price: " + ", ".join(str(p["attributes"].get("customerPrice")) for p in prices))
    need(bool(related(f"/v1/apps/{app['id']}/appAvailabilityV2")), "availability (countries)")

    open_ones = [s for s in api("GET", "/v1/reviewSubmissions", filter__app=app["id"], filter__platform="IOS")["data"]
                 if s["attributes"]["state"] not in ("COMPLETE",)]
    print("         open submissions:", [s["attributes"]["state"] for s in open_ones])
    print("\nNothing is missing that the API can see. App Privacy can't be read here; submitting checks it." if not missing
          else "\nStill missing:\n- " + "\n- ".join(missing))
    return missing


def catalog():
    data = api("GET", "/v1/appAssetLibraryRefData")["data"][0]["attributes"]
    platforms = {}
    for g in data["placementProfileGroups"]:
        name = g.get("id") or g.get("groupId") or g.get("placementGroup") or g.get("placementProfileGroup") or g.get("name")
        platforms[name] = g.get("platform")
    return data, platforms


def show_catalog():
    data, platforms = catalog()
    print("\nHeader and search images")
    print("  groups look like:", json.dumps(data["placementProfileGroups"][0])[:300])
    for t in data["placementTypes"]:
        text = json.dumps(t)
        if "HEADER" in text or "SEARCH" in text:
            print("  type:", text[:1800])
    for f in data["features"]:
        for p in f.get("placementPolicies", []):
            text = json.dumps(p)
            if f.get("feature", f.get("id", f.get("name"))) and ("HEADER" in text or "SEARCH" in text):
                print("  policy:", {k: v for k, v in f.items() if isinstance(v, str)}, text[:900])
    for s in data["imageSpecs"]:
        if any("HEADER" in x or "SEARCH" in x for x in s.get("compatiblePlacementTypes", [])):
            print("  spec:", json.dumps(s)[:700])


if __name__ == "__main__":
    mode = sys.argv[1]
    app, version = find()
    if mode == "status":
        status(app, version)
        try:
            show_catalog()
        except (ApiError, KeyError, IndexError) as e:
            print("Catalog:", repr(e))
