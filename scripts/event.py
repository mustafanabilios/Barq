#!/usr/bin/env python3
"""The In-App Event on the App Store (store/event: texts, dates and the two pictures).

event.py fill     creates it or brings it up to date. Sends nothing to App Review.
event.py status   reads what App Store Connect has.
It goes to App Review together with the version, in review.py submit.
"""
import json
import os
import sys

import appstore as store
from appstore import ApiError, api, everything
from review import upload_image

FOLDER = store.STORE / "event"
EVENT = json.loads((FOLDER / "event.json").read_text())
PICTURES = {"EVENT_CARD_ASSET": FOLDER / "card.png", "EVENT_DETAILS_PAGE_ASSET": FOLDER / "details.png"}
OPEN = {"DRAFT", "READY_FOR_REVIEW", "REJECTED"}      # Apple lets these be changed
LIMITS = (("name", 30), ("shortDescription", 50), ("longDescription", 120))


def check():
    long = [f"{l} {k}: {len(t)} of {n}" for l, texts in EVENT["texts"].items() for (k, n), t in zip(LIMITS, texts) if len(t) > n]
    if long or set(EVENT["texts"]) != set(store.LISTING):
        sys.exit(f"::error::Fix store/event/event.json first: {long or 'the languages are not those of the page'}")


def find(app):
    return next((e for e in everything(f"/v1/apps/{app['id']}/appEvents") if e["attributes"]["referenceName"] == EVENT["referenceName"]), None)


def places():
    """Apple's own list says which groups the two pictures belong to."""
    a = api("GET", "/v1/appAssetLibraryRefData")["data"][0]["attributes"]
    out = {}
    for t in a["placementTypes"]:
        name = t.get("placementType") or t.get("type") or t.get("id")
        if name and name.startswith("EVENT_"):
            out[name] = [g for m in t.get("specMappings", []) for g in (m.get("groupIds") or [m.get("groupId") or m.get("group")])]
            print("Apple knows:", name, out[name])
    return out


def fill(app):
    check()
    territories = [t["id"] for t in everything("/v1/territories")]
    attributes = {k: EVENT[k] for k in ("referenceName", "badge", "deepLink", "purpose", "priority", "primaryLocale")}
    attributes["purchaseRequirement"] = "NO_COST_ASSOCIATED"
    attributes["territorySchedules"] = [{"territories": territories, **{k: EVENT[k] for k in ("publishStart", "eventStart", "eventEnd")}}]
    event = find(app)
    if event is None:
        event = api("POST", "/v1/appEvents", {"data": {"type": "appEvents", "attributes": attributes,
                    "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})["data"]
        print("Event created")
    elif event["attributes"]["eventState"] not in OPEN:
        sys.exit(f"::error::The event is {event['attributes']['eventState']} and can't be changed now")
    else:
        api("PATCH", f"/v1/appEvents/{event['id']}", {"data": {"type": "appEvents", "id": event["id"], "attributes": attributes}})
        print("Event brought up to date")
    there = {t["attributes"]["locale"]: t for t in everything(f"/v1/appEvents/{event['id']}/localizations")}
    library = api("GET", f"/v1/apps/{app['id']}/assetLibrary")["data"]["id"]
    known = places()
    pictures = {kind: upload_image(library, path) for kind, path in PICTURES.items()}
    for locale, texts in EVENT["texts"].items():
        words = {k: t for (k, _), t in zip(LIMITS, texts)}
        if locale in there:
            text = api("PATCH", f"/v1/appEventLocalizations/{there[locale]['id']}", {"data": {"type": "appEventLocalizations", "id": there[locale]["id"], "attributes": words}})["data"]
        else:
            text = api("POST", "/v1/appEventLocalizations", {"data": {"type": "appEventLocalizations", "attributes": {"locale": locale, **words},
                       "relationships": {"appEvent": {"data": {"type": "appEvents", "id": event["id"]}}}}})["data"]
        now = placements(text["id"])
        for kind, image in pictures.items():
            old = [p for p in now if p["attributes"]["placementType"] == kind]
            if any(picture(p) == image for p in old):
                continue
            for p in old:
                api("DELETE", f"/v1/appAssetLibraryPlacements/{p['id']}")
            for group in known.get(kind) or ["DEFAULT_PROFILE"]:
                api("POST", "/v1/appAssetLibraryPlacements", {"data": {"type": "appAssetLibraryPlacements",
                    "attributes": {"placementType": kind, "placementGroup": group},
                    "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": image}},
                                      "appEventLocalization": {"data": {"type": "appEventLocalizations", "id": text["id"]}}}}})
        print(locale, "done")


def picture(placement):
    return ((placement.get("relationships", {}).get("image") or {}).get("data") or {}).get("id")


def placements(text):
    return api("GET", f"/v1/appEventLocalizations/{text}/placements", include="image", limit=20)["data"]


def status(app):
    """Prints the event and returns what is missing."""
    event = find(app)
    if event is None:
        print("MISSING  the event")
        return ["the event"]
    a, missing = event["attributes"], []
    plan = (a.get("territorySchedules") or [{}])[0]
    print(f"Event: {a['referenceName']}, {a['eventState']}, {a['badge']}, {a['deepLink']}, {plan.get('publishStart')} / {plan.get('eventStart')} to {plan.get('eventEnd')}, {len(plan.get('territories') or [])} countries")
    texts = {t["attributes"]["locale"]: t for t in everything(f"/v1/appEvents/{event['id']}/localizations")}
    for locale, wanted in EVENT["texts"].items():
        t = texts.get(locale)
        same = t is not None and [t["attributes"].get(k) for k, _ in LIMITS] == wanted
        found = {p["attributes"]["placementType"]: p["attributes"]["state"] for p in placements(t["id"])} if t else {}
        good = same and set(PICTURES) <= set(found) and not any("FAILED" in s or "PROCESSING" in s for s in found.values())
        print(("ok       " if good else "MISSING  ") + f"event {locale}: {found}")
        if not good:
            missing.append(f"event {locale}")
    return missing


if __name__ == "__main__":
    bundle = os.environ["BUNDLE_ID"]
    app = next(a for a in api("GET", "/v1/apps", filter__bundleId=bundle)["data"] if a["attributes"]["bundleId"] == bundle)
    try:
        if sys.argv[1] == "fill":
            fill(app)
        if status(app):
            sys.exit(1)
    except ApiError as e:
        sys.exit(f"::error::{e}")
