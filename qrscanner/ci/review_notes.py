#!/usr/bin/env python3
"""Puts qrscanner/ci/review-notes.txt into App Review Information > Notes of the newest
App Store version, whatever its state (also after an App Review "Information Needed")."""
import json, os, sys, time, urllib.error, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"


def call(method, path, body=None):
    now = int(time.time())
    tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                     os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body else None, method=method,
                                 headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        sys.exit(f"::error::{method} {path} -> HTTP {e.code}: {e.read().decode(errors='replace')[:700]}")


app = call("GET", f"/v1/apps?filter[bundleId]={os.environ['BUNDLE_ID']}")["data"][0]
ver = call("GET", f"/v1/apps/{app['id']}/appStoreVersions?filter[platform]=IOS&limit=5")["data"][0]
print(f"Version {ver['attributes']['versionString']}: {ver['attributes'].get('appStoreState')}")
if sys.argv[1] == "--status":
    for s in call("GET", f"/v1/reviewSubmissions?filter[app]={app['id']}&limit=5")["data"]:
        print("Review submission:", s["attributes"].get("state"), s["attributes"].get("submittedDate"))
    sys.exit(0)
notes = open(sys.argv[1]).read().strip()
detail = call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail")["data"]
call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", {"data": {
    "type": "appStoreReviewDetails", "id": detail["id"], "attributes": {"notes": notes}}})
check = call("GET", f"/v1/appStoreReviewDetails/{detail['id']}")["data"]["attributes"]["notes"]
print("Review notes saved:", check == notes, f"({len(check)} characters)")
print(check)
