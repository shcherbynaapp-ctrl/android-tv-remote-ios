#!/usr/bin/env python3
"""Shows which apps of the shared Firebase project have a Google Analytics data
stream, and (with FIX=1) tries to create the missing iOS streams.

Without a data stream an app sends no Analytics data. Firebase usually creates
the stream when an app is added in the console; apps added through the API
may not get one.

Env: FIREBASE_SERVICE_ACCOUNT, FIREBASE_PROJECT_ID (optional), FIX=1, BUNDLE_ID
"""
import base64
import json
import os
import sys
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import firebase_ios_config as fic  # noqa: E402
from firebase_ios_config import access_token, API  # noqa: E402
fic.SCOPES += " https://www.googleapis.com/auth/analytics.edit"

GA = "https://analyticsadmin.googleapis.com/v1beta"


def req(token, method, url, body=None):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method,
                               headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(r) as f:
            raw = f.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"_error": e.code, "_detail": e.read().decode(errors="replace")[:500]}


raw = os.environ["FIREBASE_SERVICE_ACCOUNT"].strip()
if not raw.startswith("{"):
    raw = base64.b64decode(raw).decode()
sa = json.loads(raw)
project = os.environ.get("FIREBASE_PROJECT_ID") or sa["project_id"]
token = access_token(sa)

apps = req(token, "GET", f"{API}/projects/{project}/iosApps?pageSize=100").get("apps", [])
details = req(token, "GET", f"{API}/projects/{project}/analyticsDetails")
if "_error" in details:
    print(f"analyticsDetails: {details}")
    pid = os.environ.get("GA_PROPERTY_ID", "")
    streams = req(token, "GET", f"{GA}/properties/{pid}/dataStreams?pageSize=50")
    print("GA data streams:", json.dumps(streams)[:1500])
    details = {"analyticsProperty": {"id": f"properties/{pid}"}, "streamMappings": [
        {"app": "x/" + s_["iosAppStreamData"]["firebaseAppId"], "streamId": s_["name"].split("/")[-1]}
        for s_ in streams.get("dataStreams", []) if "iosAppStreamData" in s_]}
prop = details.get("analyticsProperty", {})
print(f"Analytics property: {prop.get('displayName')} ({prop.get('id')})")
mapped = {m["app"].split("/")[-1]: m for m in details.get("streamMappings", [])}
missing = []
for a in apps:
    m = mapped.get(a["appId"])
    state = f"stream {m.get('streamId')} {m.get('measurementId', '')}" if m else "NO STREAM"
    print(f"  {a.get('bundleId'):40} {a.get('displayName', '')[:30]:30} {state}")
    if not m:
        missing.append(a)

if os.environ.get("FIX") != "1" or not missing:
    sys.exit(0)

pid = prop.get("id", "").split("/")[-1]
if os.environ.get("BUNDLE_ID") and not any(a.get("bundleId") == os.environ["BUNDLE_ID"] for a in missing):
    sys.exit(0)

# The Analytics Admin API refuses to create app streams ("use the Firebase API").
# Firebase's addGoogleAnalytics with the SAME property re-links existing iOS
# streams by bundle ID and provisions a new stream for apps that have none.
import time  # noqa: E402
print(f"\naddGoogleAnalytics(property {pid}) to provision missing streams")
op = req(token, "POST", f"{API}/projects/{project}:addGoogleAnalytics", {"analyticsPropertyId": pid})
print("  started:", json.dumps(op)[:600])
for _ in range(30):
    if "_error" in op or op.get("done"):
        break
    time.sleep(5)
    op = req(token, "GET", f"{API}/{op['name']}")
print("  result:", json.dumps(op)[:800])
streams = req(token, "GET", f"{GA}/properties/{pid}/dataStreams?pageSize=50")
ok = any(s_.get("iosAppStreamData", {}).get("bundleId") == os.environ.get("BUNDLE_ID")
         for s_ in streams.get("dataStreams", []))
print("Stream for", os.environ.get("BUNDLE_ID"), "now:", "PRESENT" if ok else "STILL MISSING")
sys.exit(0 if ok else 1)
