#!/usr/bin/env python3
"""Fills in App Store Connect for the first release through the API.

Price Free, all territories except China mainland, copyright, App Review
contact (copied from the old app given in COPY_FROM_BUNDLE) and notes,
TestFlight internal group with the same testers as the old app, export
compliance and the newest build attached to the version.
Personal data (names, e-mail, phone) is never printed: the repository is public.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID, COPY_FROM_BUNDLE, COPYRIGHT
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None, ok404=False):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        msg = e.read().decode(errors="replace")
        if ok404 and e.code == 404:
            return {}
        raise RuntimeError(f"{method} {path.split('?')[0]} -> HTTP {e.code}: {msg[:700]}") from None


def items(path):
    out, url = [], path
    while url:
        res = call("GET", url)
        out += res.get("data", [])
        url = res.get("links", {}).get("next")
    return out


def mask(s):
    return (s[:1] + "***") if s else "(empty)"


problems = []


def step(name, fn):
    print(f"\n== {name}")
    try:
        fn()
    except Exception as e:  # keep going, report at the end
        print(f"::error::{name}: {e}")
        problems.append(name)


bundle = os.environ["BUNDLE_ID"]
app = call("GET", f"/v1/apps?filter[bundleId]={bundle}")["data"][0]
aid = app["id"]
print(f"App {app['attributes']['name']} ({bundle}) id={aid}")
old = call("GET", f"/v1/apps?filter[bundleId]={os.environ['COPY_FROM_BUNDLE']}")["data"]
old_id = old[0]["id"] if old else None
pbx = open(os.environ.get("PBXPROJ") or "TVRemote.xcodeproj/project.pbxproj", encoding="utf-8").read()
wanted = re.search(r"MARKETING_VERSION[ =:]+\"?([0-9.]+)", pbx).group(1)
versions = items(f"/v1/apps/{aid}/appStoreVersions?filter[platform]=IOS&limit=50")
ver = next((v for v in versions if v["attributes"]["versionString"] == wanted), None)
if not ver:
    ver = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions",
               "attributes": {"platform": "IOS", "versionString": wanted},
               "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
vid = ver["id"]
print(f"Version {wanted}: {ver['attributes']['appStoreState']}")


def price():
    sched = call("GET", f"/v1/apps/{aid}/appPriceSchedule?include=manualPrices", ok404=True)
    if sched.get("data") and sched.get("included"):
        print("Price schedule already set:", [i["id"] for i in sched["included"]][:3])
        pp = call("GET", f"/v1/appPriceSchedules/{sched['data']['id']}/manualPrices?include=appPricePoint&limit=5")
        for i in pp.get("included", []):
            print("  price point", i["attributes"].get("customerPrice"))
        return
    points = items(f"/v1/apps/{aid}/appPricePoints?filter[territory]=USA&limit=200")
    free = next(p for p in points if float(p["attributes"]["customerPrice"]) == 0)
    call("POST", "/v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {
        "app": {"data": {"type": "apps", "id": aid}},
        "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
        "manualPrices": {"data": [{"type": "appPrices", "id": "${p0}"}]}}},
        "included": [{"type": "appPrices", "id": "${p0}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
    print("Price set: Free")


def availability():
    av = call("GET", f"/v1/apps/{aid}/appAvailabilityV2", ok404=True).get("data")
    if av:
        tas = items(f"/v2/appAvailabilities/{av['id']}/territoryAvailabilities?include=territory&limit=200")
        on = [t for t in tas if t["attributes"].get("available")]
        print(f"Availability exists: {len(on)} of {len(tas)} territories available")
        chn = next((t for t in tas if t["relationships"]["territory"]["data"]["id"] == "CHN"), None)
        if chn and chn["attributes"].get("available"):
            call("PATCH", f"/v1/territoryAvailabilities/{chn['id']}", {"data": {
                "type": "territoryAvailabilities", "id": chn["id"], "attributes": {"available": False}}})
            print("China mainland turned off")
        else:
            print("China mainland already off")
        return
    terr = [t["id"] for t in items("/v1/territories?limit=200")]
    inc = [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": t != "CHN"},
            "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in terr]
    call("POST", "/v2/appAvailabilities", {"data": {"type": "appAvailabilities",
         "attributes": {"availableInNewTerritories": True},
         "relationships": {"app": {"data": {"type": "apps", "id": aid}},
                           "territoryAvailabilities": {"data": [{"type": i["type"], "id": i["id"]} for i in inc]}}},
         "included": inc})
    print(f"Availability created: {len(terr) - 1} territories, China mainland off")


def copyright():
    call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid,
         "attributes": {"copyright": os.environ["COPYRIGHT"]}}})
    print("Copyright:", os.environ["COPYRIGHT"])


NOTES = """This app is a free Wi-Fi remote control for TVs and streaming boxes running Android TV or Google TV (Sony, TCL, Philips, Hisense, Chromecast with Google TV, Nvidia Shield and others). It uses the Android TV Remote protocol v2 over the local network. No account or sign-in is needed. No ads, no in-app purchases.

How to test:
1. Connect the iPhone and an Android TV / Google TV device to the same Wi-Fi network.
2. Open the app, allow Local Network access, and pick the TV in the list (or enter its IP address).
3. The TV shows a 6-character code. Enter it in the app (needed only once per TV).
4. Use the Remote, Touchpad and More (keyboard, apps) tabs to control the TV.
"""


def review():
    src = None
    if old_id:
        for v in items(f"/v1/apps/{old_id}/appStoreVersions?filter[platform]=IOS&limit=20"):
            d = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail", ok404=True).get("data")
            if d and d["attributes"].get("contactEmail"):
                src = d["attributes"]
                break
    if not src:
        raise RuntimeError("no review contact found in the old app")
    urls = re.findall(r"https?://\S+", src.get("notes") or "")
    video = [u for u in urls if "youtu" in u or "vimeo" in u or "drive.google" in u]
    notes = (open(os.environ["REVIEW_NOTES"]).read() if os.environ.get("REVIEW_NOTES") else NOTES) + (f"\nVideo of the app working with a real Android TV: {video[0]}\n" if video else "")
    attrs = {k: src.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")}
    attrs.update(demoAccountRequired=False, notes=notes)
    print("Contact copied:", {k: mask(v) for k, v in attrs.items() if k.startswith("contact")}, "video:", bool(video))
    cur = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail", ok404=True).get("data")
    if cur:
        call("PATCH", f"/v1/appStoreReviewDetails/{cur['id']}", {"data": {
            "type": "appStoreReviewDetails", "id": cur["id"], "attributes": attrs}})
        print("App Review Information updated")
    else:
        call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
             "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        print("App Review Information created")


build = {}


def wait_build():
    for i in range(int(os.environ.get("WAIT_TRIES", "20"))):
        bs = call("GET", f"/v1/builds?filter[app]={aid}&sort=-uploadedDate&limit=20").get("data", [])
        if i == 0:
            pre = items(f"/v1/apps/{aid}/preReleaseVersions?limit=20")
            print("Pre-release versions:", [p["attributes"].get("version") for p in pre])
            ups = call("GET", f"/v1/apps/{aid}/buildUploads?limit=10", ok404=True).get("data", [])
            for u in ups:
                a = u["attributes"]
                print("Upload:", a.get("cfBundleShortVersionString"), a.get("cfBundleVersion"), a.get("state"))
        if bs:
            b = bs[0]
            st = b["attributes"]["processingState"]
            print(f"Build {b['attributes']['version']}: {st}, uploaded {b['attributes']['uploadedDate']}")
            if st == "VALID":
                build.update(b)
                return
            if st in ("FAILED", "INVALID"):
                raise RuntimeError(f"build is {st}")
        else:
            print("No build yet")
        time.sleep(30)
    raise RuntimeError("build still processing after 20 minutes")


def compliance():
    enc = build["attributes"].get("usesNonExemptEncryption")
    if enc is None:
        call("PATCH", f"/v1/builds/{build['id']}", {"data": {"type": "builds", "id": build["id"],
             "attributes": {"usesNonExemptEncryption": False}}})
        print("Export compliance: no non-exempt encryption")
    else:
        print(f"Export compliance already answered: usesNonExemptEncryption={enc}")


def attach():
    call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": build["id"]}})
    print(f"Build {build['attributes']['version']} attached to version {wanted}")


def testflight():
    groups = items(f"/v1/apps/{aid}/betaGroups?limit=50")
    grp = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
    if not grp:
        grp = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups",
                   "attributes": {"name": "Internal", "isInternalGroup": True, "hasAccessToAllBuilds": True},
                   "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
        print("Created internal group 'Internal'")
    else:
        print(f"Internal group exists: {grp['attributes']['name']}")
    have = {t["id"] for t in items(f"/v1/betaGroups/{grp['id']}/betaTesters?limit=200")}
    testers = []
    if old_id:
        for g in items(f"/v1/apps/{old_id}/betaGroups?limit=50"):
            if g["attributes"].get("isInternalGroup"):
                testers += items(f"/v1/betaGroups/{g['id']}/betaTesters?limit=200")
    new = [t for t in {t["id"]: t for t in testers}.values() if t["id"] not in have]
    for t in new:
        try:
            call("POST", f"/v1/betaGroups/{grp['id']}/relationships/betaTesters",
                 {"data": [{"type": "betaTesters", "id": t["id"]}]})
        except RuntimeError as e:
            print("Direct assignment refused, inviting by e-mail instead:", str(e).split("detail")[-1][:80])
            a = t["attributes"]
            call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {
                "email": a.get("email"), "firstName": a.get("firstName"), "lastName": a.get("lastName")},
                "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": grp["id"]}]}}}})
    print(f"Testers in group: {len(have) + len(new)} (added {len(new)})")


def info():
    for i in items(f"/v1/apps/{aid}/appInfos"):
        a = i["attributes"]
        print(f"App info {a.get('state') or a.get('appStoreState')}: age rating {a.get('appStoreAgeRating')}")
        cat = call("GET", f"/v1/appInfos/{i['id']}/primaryCategory", ok404=True).get("data")
        print("  primary category:", cat["id"] if cat else None)


step("Price", price)
step("Availability", availability)
step("Copyright", copyright)
step("App Review Information", review)
if os.environ.get("ONLY_TESTERS") != "1":
    step("Wait for build", wait_build)
if build:
    step("Export compliance", compliance)
    step("Attach build", attach)
step("TestFlight internal group", testflight)
step("App Information (read only)", info)
print("\nProblems:", problems or "none")
sys.exit(1 if problems else 0)
