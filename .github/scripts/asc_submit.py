#!/usr/bin/env python3
"""Checks the editable App Store version, attaches the newest valid build of that
version and submits it for App Review.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID,
     DRY_RUN=1 to only check and print (changes nothing).
Stops without submitting if anything required is missing.
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com"
DRY = os.environ.get("DRY_RUN") == "1"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def call(method, path, body=None):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{method} {path} -> HTTP {e.code}: {e.read().decode(errors='replace')}") from None


def items(path):
    out, url = [], path
    while url:
        res = call("GET", url)
        out += res.get("data", [])
        url = res.get("links", {}).get("next")
    return out


problems = []
bundle = os.environ.get("BUNDLE_ID", "com.atv.universalremote")
app = call("GET", f"/v1/apps?filter[bundleId]={bundle}")["data"][0]
aid = app["id"]

pbx = open(os.environ.get("PBXPROJ") or "TVRemote.xcodeproj/project.pbxproj", encoding="utf-8").read()
wanted = re.search(r"MARKETING_VERSION[ =:]+\"?([0-9.]+)", pbx).group(1)
versions = items(f"/v1/apps/{aid}/appStoreVersions?filter[platform]=IOS&limit=50")
ver = next((v for v in versions if v["attributes"]["versionString"] == wanted), None)
if not ver:
    sys.exit(f"Version {wanted} not found in App Store Connect")
vid, state = ver["id"], ver["attributes"]["appStoreState"]
print(f"Version {wanted}: {state}")
if state not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"):
    sys.exit(f"Version {wanted} is {state}: nothing to submit")

# Newest valid build of this version
pre = items(f"/v1/preReleaseVersions?filter[app]={aid}&filter[version]={wanted}&filter[platform]=IOS")
builds = items(f"/v1/builds?filter[preReleaseVersion]={pre[0]['id']}&sort=-uploadedDate&limit=50") if pre else []
builds = [b for b in builds if b["attributes"]["processingState"] == "VALID" and not b["attributes"]["expired"]]
if not builds:
    sys.exit(f"No valid build for version {wanted}")
build = builds[0]
print(f"Build {build['attributes']['version']} ({wanted}), uploaded {build['attributes']['uploadedDate']}, "
      f"encryption={build['attributes']['usesNonExemptEncryption']}")
if build["attributes"]["usesNonExemptEncryption"] is None:
    problems.append("build: export compliance (encryption) not answered")

# Texts and screenshots in every language
first = len(versions) == 1
locs = items(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=200")
for l in locs:
    a = l["attributes"]
    miss = [k for k in ("description", "keywords", "supportUrl") if not a.get(k)]
    if not first and not a.get("whatsNew"):
        miss.append("whatsNew")
    sets = items(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?limit=50")
    shots = sum(len(items(f"/v1/appScreenshotSets/{s['id']}/appScreenshots?limit=50")) for s in sets)
    if miss:
        problems.append(f"{a['locale']}: missing {miss}")
    print(f"  {a['locale']:8} ok={not miss} screenshots={shots} whatsNew={(a.get('whatsNew') or '')[:40]!r}")
if not any(len(items(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?limit=50")) for l in locs
           if l["attributes"]["locale"] == "en-US"):
    problems.append("en-US: no screenshots")
print(f"{len(locs)} languages checked")

review = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
if not review or not review["attributes"].get("contactEmail"):
    problems.append("App Review contact details missing")

if problems:
    print("\nPROBLEMS:\n" + "\n".join("  - " + p for p in problems))
    sys.exit(1)

current = call("GET", f"/v1/appStoreVersions/{vid}/build").get("data")
print(f"Attached build now: {current['id'] if current else None}")
if DRY:
    print("\nDRY RUN: everything is ready. Nothing changed.")
    sys.exit(0)

if not current or current["id"] != build["id"]:
    call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build",
         {"data": {"type": "builds", "id": build["id"]}})
    print(f"Attached build {build['attributes']['version']}")

# Reuse an open review submission, or create one
subs = items(f"/v1/reviewSubmissions?filter[app]={aid}&filter[platform]=IOS&limit=20")
sub = next((s for s in subs if s["attributes"]["state"] == "READY_FOR_REVIEW"), None)
if not sub:
    sub = call("POST", "/v1/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
    print(f"Created review submission {sub['id']}")
existing = items(f"/v1/reviewSubmissions/{sub['id']}/items?limit=50")
if not existing:
    call("POST", "/v1/reviewSubmissionItems", {"data": {
        "type": "reviewSubmissionItems",
        "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    print("Added version to the submission")
res = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
    "type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
print(f"Submitted for review: state={res['data']['attributes']['state']}")
ver = call("GET", f"/v1/appStoreVersions/{vid}")["data"]
print(f"Version {wanted} is now {ver['attributes']['appStoreState']}")
