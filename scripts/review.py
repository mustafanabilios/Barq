#!/usr/bin/env python3
"""The last step before App Review.

review.py status   reads what App Store Connect has and lists what is missing. Changes nothing.
review.py images   uploads the product page header and search images from store/creative.
review.py submit   checks everything, and sends the version to App Review only if nothing is missing. An event in store/event goes with it.
review.py take_back   takes a waiting version out of App Review, only if a newer build is ready to take its place.
"""
import hashlib
import os
import sys
import time
import urllib.request

import appstore as store
from appstore import ApiError, api, everything, state

LOCALES = list(store.LISTING)
ART = store.STORE / "creative"
KINDS = {"PRODUCT_PAGE_HEADER_ASSET": lambda l: ART / "header.png", "APP_STORE_SEARCH_RESULTS_ASSET": lambda l: ART / f"search-{l}.png"}


def find():
    bundle = os.environ["BUNDLE_ID"]
    app = next(a for a in api("GET", "/v1/apps", filter__bundleId=bundle)["data"] if a["attributes"]["bundleId"] == bundle)
    versions = [v for v in everything(f"/v1/apps/{app['id']}/appStoreVersions") if v["attributes"]["platform"] == "IOS"]
    version = next((v for v in versions if v["attributes"]["versionString"] == store.VERSION), None)
    if sys.argv[1] == "status":
        for v in versions:
            build = related(f"/v1/appStoreVersions/{v['id']}/build")
            print(f"On the App Store page: {v['attributes']['versionString']}, {state(v)}, build {build['attributes']['version'] if build else 'none'}")
        for b in api("GET", "/v1/builds", filter__app=app["id"], sort="-uploadedDate", limit=4, include="preReleaseVersion")["data"]:
            print(f"Uploaded: build {b['attributes']['version']}, {b['attributes']['processingState']}, {b['attributes']['uploadedDate']}")
    if version is None and sys.argv[1] == "status" and versions:
        print(f"There is no {store.VERSION} on the App Store yet. This is the newest version there:")
        version = versions[0]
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
            same = t.get("name") == store.LISTING[l]["name"] and t.get("subtitle") == store.LISTING[l]["subtitle"] and t.get("privacyPolicyUrl") == store.site(l, "/privacy")
            need(bool(same), f"{l}: name, subtitle, privacy link {t.get('privacyPolicyUrl')}")
        extra = set(texts) - set(LOCALES)
        if extra:
            print("         other languages on the page:", sorted(extra))
        rating = related(f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
        empty = [k for k, v in (rating or {"attributes": {}})["attributes"].items() if v is None]
        optional = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl", "gamblingAndContests", "gracRatingClassificationNumber"}
        need(bool(rating) and not set(empty) - optional, f"age rating answered (App Information > Age Ratings), empty: {sorted(set(empty) - optional)}")

    for t in everything(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations"):
        l, a = t["attributes"]["locale"], t["attributes"]
        need(bool(a.get("description") and a.get("keywords")) and a.get("supportUrl") == store.site(l, "/support") and a.get("marketingUrl") == store.site(l),
             f"{l}: description, keywords, links {a.get('supportUrl')} {a.get('marketingUrl')}")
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


def upload_image(library, path):
    """Uploads a picture once. The name in the library carries its checksum, so running again reuses it."""
    data = path.read_bytes()
    name = f"barq-{path.stem}-{hashlib.md5(data).hexdigest()[:10]}"
    image = next((i for i in everything(f"/v1/appAssetLibraries/{library}/images", filter__referenceName=name)
                  if i["attributes"]["state"] not in ("AWAITING_UPLOAD", "FAILED", "ARCHIVED")), None)
    if image is None:
        image = api("POST", "/v1/appAssetLibraryImages", {"data": {"type": "appAssetLibraryImages",
                    "attributes": {"fileName": path.name, "fileSize": len(data), "category": "CREATIVE_ASSETS", "referenceName": name},
                    "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": library}}}}})["data"]
        for op in image["attributes"]["uploadOperations"]:
            req = urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]])
            for h in op["requestHeaders"]:
                req.add_header(h["name"], h["value"])
            urllib.request.urlopen(req, timeout=180).read()
        api("PATCH", f"/v1/appAssetLibraryImages/{image['id']}", {"data": {"type": "appAssetLibraryImages", "id": image["id"], "attributes": {"uploaded": True}}})
    for _ in range(60):
        a = api("GET", f"/v1/appAssetLibraryImages/{image['id']}")["data"]["attributes"]
        if a["state"] == "FAILED":
            raise ApiError(f"{path.name}: {a.get('stateDetails')}")
        if a["state"] not in ("AWAITING_UPLOAD", "UPLOAD_COMPLETE"):
            return image["id"]
        time.sleep(5)
    raise ApiError(f"{path.name}: still processing after 5 minutes")


def placements(localization, kind):
    return api("GET", f"/v1/appStoreVersionLocalizations/{localization}/placements", filter__placementType=kind, include="image", limit=10)


def images(app, version):
    """Puts the header and search picture on every language."""
    library = api("GET", f"/v1/apps/{app['id']}/assetLibrary")["data"]["id"]
    uploaded = {}
    for t in everything(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations"):
        locale = t["attributes"]["locale"]
        if locale not in LOCALES:
            continue
        for kind, file_for in KINDS.items():
            path = file_for(locale)
            if path not in uploaded:
                uploaded[path] = upload_image(library, path)
            now = placements(t["id"], kind)
            names = {i["id"]: i["attributes"].get("referenceName") or "" for i in now.get("included", [])}
            current = [(p["id"], ((p.get("relationships", {}).get("image") or {}).get("data") or {}).get("id")) for p in now["data"]]
            if any(image == uploaded[path] for _, image in current):
                print(f"{locale} {kind}: already there")
                continue
            if any(not names.get(image, "").startswith("barq-") for _, image in current):
                raise ApiError(f"{locale} {kind}: there is already a picture that this script didn't add. Remove it by hand to use ours")
            for placement, _ in current:
                api("DELETE", f"/v1/appAssetLibraryPlacements/{placement}")
            api("POST", "/v1/appAssetLibraryPlacements", {"data": {"type": "appAssetLibraryPlacements",
                "attributes": {"placementType": kind, "placementGroup": "DEFAULT_PROFILE"},
                "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": uploaded[path]}},
                                  "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": t["id"]}}}}})
            print(f"{locale} {kind}: added")


def art_status(version):
    missing = []
    for t in everything(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations"):
        for kind in KINDS:
            found = [p["attributes"]["state"] for p in placements(t["id"], kind)["data"]]
            good = bool(found) and not any("FAILED" in s or "PROCESSING" in s for s in found)
            print(("ok       " if good else "MISSING  ") + f"{t['attributes']['locale']}: {kind} {found}")
            if not good:
                missing.append(f"{t['attributes']['locale']}: {kind}")
    return missing


def use_newest_build(app, version):
    """Puts the last uploaded build on the page, so an older one is never sent by mistake."""
    for _ in range(40):
        builds = api("GET", "/v1/builds", filter__app=app["id"], sort="-uploadedDate", limit=1,
                     **{"filter__preReleaseVersion.version": store.VERSION})["data"]
        if not builds:
            sys.exit(f"::error::No build of {store.VERSION} has been uploaded")
        newest = builds[0]
        if newest["attributes"]["processingState"] != "PROCESSING":
            break
        print(f"Build {newest['attributes']['version']} is still being processed by Apple, waiting")
        time.sleep(30)
    if newest["attributes"]["processingState"] != "VALID":
        sys.exit(f"::error::Build {newest['attributes']['version']} is {newest['attributes']['processingState']}")
    current = related(f"/v1/appStoreVersions/{version['id']}/build")
    if not current or current["id"] != newest["id"]:
        api("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build", {"data": {"type": "builds", "id": newest["id"]}})
        print(f"Build {newest['attributes']['version']} is now the one on the page")


def submit(app, version):
    store.only_from_main()
    if state(version) in ("WAITING_FOR_REVIEW", "IN_REVIEW"):
        print("Already with App Review:", state(version))
        return
    use_newest_build(app, version)
    import event as news
    event = news.find(app)
    waiting = event is not None and event["attributes"]["eventState"] in news.OPEN
    if status(app, version) + art_status(version) + (news.status(app) if waiting else []):
        sys.exit("::error::Not submitted. The lines marked MISSING say what to fix")
    draft = next((s for s in api("GET", "/v1/reviewSubmissions", filter__app=app["id"], filter__platform="IOS")["data"]
                  if s["attributes"]["state"] == "READY_FOR_REVIEW"), None)
    if draft is None:
        draft = api("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                    "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})["data"]
    if not everything(f"/v1/reviewSubmissions/{draft['id']}/items"):
        api("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": draft["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
        if waiting:
            api("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": draft["id"]}},
                "appEvent": {"data": {"type": "appEvents", "id": event["id"]}}}}})
    api("PATCH", f"/v1/reviewSubmissions/{draft['id']}", {"data": {"type": "reviewSubmissions", "id": draft["id"], "attributes": {"submitted": True}}})
    print("\nSent to App Review. State:", state(find()[1]))
    if waiting:
        print("The event:", news.find(app)["attributes"]["eventState"])


def take_back(app, version):
    """A version that waits keeps its place until everything that replaces it is really there."""
    store.only_from_main()
    if state(version) != "WAITING_FOR_REVIEW":
        print("Not waiting for review:", state(version))
        return
    newest = api("GET", "/v1/builds", filter__app=app["id"], sort="-uploadedDate", limit=1, **{"filter__preReleaseVersion.version": store.VERSION})["data"][0]
    current = related(f"/v1/appStoreVersions/{version['id']}/build")
    if newest["id"] == current["id"] or newest["attributes"]["processingState"] != "VALID":
        sys.exit(f"::error::Left where it is. The newest build is {newest['attributes']['version']}, {newest['attributes']['processingState']}")
    import event as news
    if news.status(app):
        sys.exit("::error::Left where it is. The event isn't complete")
    for s in api("GET", "/v1/reviewSubmissions", filter__app=app["id"], filter__platform="IOS")["data"]:
        if s["attributes"]["state"] == "WAITING_FOR_REVIEW":
            api("PATCH", f"/v1/reviewSubmissions/{s['id']}", {"data": {"type": "reviewSubmissions", "id": s["id"], "attributes": {"canceled": True}}})
    for _ in range(60):
        if state(find()[1]) in store.EDITABLE:
            break
        time.sleep(10)
    print("Taken back. State:", state(find()[1]))


if __name__ == "__main__":
    mode = sys.argv[1]
    app, version = find()
    try:
        if mode == "status":
            status(app, version)
            art_status(version)
        elif mode == "take_back":
            take_back(app, version)
        elif mode == "images":
            images(app, version)
            if art_status(version):
                sys.exit(1)
        elif mode == "submit":
            submit(app, version)
    except ApiError as e:
        sys.exit(f"::error::{e}")
