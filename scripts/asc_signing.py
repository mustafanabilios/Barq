#!/usr/bin/env python3
"""Prepares App Store signing through the App Store Connect API.

1. Registers the bundle ID if it doesn't exist yet, and turns on the Hotspot capability.
2. Finds the distribution certificate that matches the imported .p12 (by serial number).
3. Creates a fresh App Store provisioning profile for that bundle ID + certificate.
4. Checks that the app record exists in App Store Connect.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID, CERT_SERIAL, PROFILE_OUT, GITHUB_ENV
"""
import json
import os
import re
import sys
import time
import base64
import urllib.error
import urllib.parse
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
KEY_ID = os.environ["ASC_KEY_ID"].strip()
ISSUER = os.environ["ASC_ISSUER_ID"].strip()
BUNDLE_ID = os.environ["BUNDLE_ID"].strip()
CERT_SERIAL = os.environ["CERT_SERIAL"].strip()
PROFILE_OUT = os.environ["PROFILE_OUT"]
PROFILE_NAME = os.environ.get("PROFILE_NAME", "Barq App Store CI")


def fail(message):
    print(f"::error::{message}")
    sys.exit(1)


def private_key():
    raw = os.environ["ASC_PRIVATE_KEY"].replace("\r\n", "\n").replace("\r", "\n").replace("\\n", "\n").strip()
    m = re.search(r"-----BEGIN ([A-Z ]*PRIVATE KEY)-----(.*)-----END \1-----", raw, re.S)
    if not m:
        fail("ASC_PRIVATE_KEY is not a PEM private key")
    body = re.sub(r"\s+", "", m.group(2))
    lines = [body[i:i + 64] for i in range(0, len(body), 64)]
    return f"-----BEGIN {m.group(1)}-----\n" + "\n".join(lines) + f"\n-----END {m.group(1)}-----\n"


KEY = private_key()


def token():
    now = int(time.time())
    return jwt.encode({"iss": ISSUER, "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      KEY, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})


def api(method, path, body=None, params=None):
    url = API + path
    if params:
        url += "?" + urllib.parse.urlencode(params)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token())
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            raw = resp.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        fail(f"App Store Connect API {method} {path} failed ({e.code}): {detail[:800]}")


def norm_serial(s):
    return s.lower().replace(":", "").lstrip("0")


# 1. Bundle ID
found = api("GET", "/v1/bundleIds", params={"filter[identifier]": BUNDLE_ID, "limit": 200})
bundle = next((b for b in found.get("data", []) if b["attributes"]["identifier"] == BUNDLE_ID), None)
if bundle is None:
    print(f"Registering bundle ID {BUNDLE_ID}")
    bundle = api("POST", "/v1/bundleIds", body={"data": {"type": "bundleIds", "attributes": {
        "identifier": BUNDLE_ID, "name": "Barq", "platform": "IOS"}}})["data"]
bundle_id = bundle["id"]
print(f"Bundle ID ready: {BUNDLE_ID} ({bundle_id})")

# Joining the Android's network needs the Hotspot Configuration capability on the bundle ID.
enabled = {c["attributes"]["capabilityType"] for c in api("GET", f"/v1/bundleIds/{bundle_id}/bundleIdCapabilities").get("data", [])}
if "HOT_SPOT" not in enabled:
    api("POST", "/v1/bundleIdCapabilities", body={"data": {
        "type": "bundleIdCapabilities",
        "attributes": {"capabilityType": "HOT_SPOT", "settings": []},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle_id}}},
    }})
    print("Turned on the Hotspot capability")

# 2. Certificate
certs = api("GET", "/v1/certificates", params={"limit": 200})
wanted = norm_serial(CERT_SERIAL)
cert = next((c for c in certs.get("data", []) if norm_serial(c["attributes"].get("serialNumber", "")) == wanted), None)
if cert is None:
    listed = ", ".join(f'{c["attributes"].get("certificateType")}:{c["attributes"].get("serialNumber")}' for c in certs.get("data", []))
    fail(f"No certificate in this team matches the .p12 serial {CERT_SERIAL}. Team certificates: {listed}")
print(f'Certificate: {cert["attributes"].get("name")} ({cert["attributes"].get("certificateType")})')

# 3. Profile: replace any previous CI profile with the same name.
existing = api("GET", "/v1/profiles", params={"filter[name]": PROFILE_NAME, "limit": 200})
for p in existing.get("data", []):
    if p["attributes"]["name"] == PROFILE_NAME:
        api("DELETE", f'/v1/profiles/{p["id"]}')
profile = api("POST", "/v1/profiles", body={"data": {
    "type": "profiles",
    "attributes": {"name": PROFILE_NAME, "profileType": "IOS_APP_STORE"},
    "relationships": {
        "bundleId": {"data": {"type": "bundleIds", "id": bundle_id}},
        "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]},
    },
}})["data"]
with open(PROFILE_OUT, "wb") as f:
    f.write(base64.b64decode(profile["attributes"]["profileContent"]))
print(f"Profile created: {PROFILE_NAME}")

# 4. App record
apps = api("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE_ID, "limit": 10})
app = next((a for a in apps.get("data", []) if a["attributes"]["bundleId"] == BUNDLE_ID), None)
if app is None:
    fail(f"No app in App Store Connect uses {BUNDLE_ID} yet. Create it (My Apps > + > New App, bundle ID {BUNDLE_ID}), then run this workflow again.")
print(f'App record: {app["attributes"]["name"]} ({app["id"]})')

# 5. Next build number: higher than anything already uploaded.
builds = api("GET", "/v1/builds", params={"filter[app]": app["id"], "sort": "-uploadedDate", "limit": 50})
highest = 0
for b in builds.get("data", []):
    try:
        highest = max(highest, int(str(b["attributes"].get("version", "0")).split(".")[0]))
    except ValueError:
        pass
requested = os.environ.get("REQUESTED_BUILD", "").strip()
next_build = int(requested) if requested.isdigit() else highest + 1
print(f"Highest uploaded build: {highest}; this build: {next_build}")

with open(os.environ["GITHUB_ENV"], "a") as env:
    env.write(f"PROFILE_NAME={PROFILE_NAME}\n")
    env.write(f"APP_ID={app['id']}\n")
    env.write(f"BUILD_NUMBER={next_build}\n")
