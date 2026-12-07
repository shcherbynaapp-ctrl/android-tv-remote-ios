#!/usr/bin/env python3
"""Read-only release audit: prints what is filled in App Store Connect and what is missing.

Only GET requests. Nothing is changed in App Store Connect.
Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def get(path):
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token()})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"_error": f"HTTP {e.code}: {e.read().decode(errors='replace')[:400]}"}


def all_items(path):
    items, url = [], path
    while url:
        res = get(url)
        if "_error" in res:
            print("  !", path, res["_error"])
            return items
        items += res.get("data", [])
        url = res.get("links", {}).get("next")
    return items


def show(title, obj):
    print(f"\n=== {title} ===")
    print(json.dumps(obj, ensure_ascii=False, indent=1)[:6000])


bundle = os.environ.get("BUNDLE_ID", "com.atv.universalremote")
apps = get(f"/v1/apps?filter[bundleId]={bundle}")
if not apps.get("data"):
    print("App not found", apps)
    sys.exit(1)
app = apps["data"][0]
aid = app["id"]
show("APP", app["attributes"])

# Versions
versions = all_items(f"/v1/apps/{aid}/appStoreVersions?limit=50")
show("VERSIONS", [{"id": v["id"], **v["attributes"]} for v in versions])
ver = next((v for v in versions if v["attributes"].get("appStoreState") not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION")), versions[0] if versions else None)
if ver:
    vid = ver["id"]
    show("VERSION BUILD", get(f"/v1/appStoreVersions/{vid}/build").get("data"))
    show("REVIEW DETAIL", get(f"/v1/appStoreVersions/{vid}/appStoreReviewDetail"))
    show("PHASED RELEASE", get(f"/v1/appStoreVersions/{vid}/appStoreVersionPhasedRelease"))
    show("SUBMISSION", get(f"/v1/appStoreVersions/{vid}/appStoreVersionSubmission"))
    show("AGE RATING (version)", get(f"/v1/appStoreVersions/{vid}/ageRatingDeclaration"))
    locs = all_items(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=200")
    print(f"\n=== VERSION LOCALIZATIONS: {len(locs)} ===")
    for l in locs:
        a = l["attributes"]
        missing = [k for k in ("description", "keywords", "supportUrl") if not a.get(k)]
        sets = all_items(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?limit=50")
        shots = {}
        for s in sets:
            n = len(all_items(f"/v1/appScreenshotSets/{s['id']}/appScreenshots?limit=50"))
            shots[s["attributes"]["screenshotDisplayType"]] = n
        print(f"{a['locale']:8} desc={len(a.get('description') or '')} kw={len(a.get('keywords') or '')} "
              f"promo={len(a.get('promotionalText') or '')} support={bool(a.get('supportUrl'))} "
              f"marketing={bool(a.get('marketingUrl'))} whatsNew={bool(a.get('whatsNew'))} "
              f"missing={missing} shots={shots}")

# App info
infos = all_items(f"/v1/apps/{aid}/appInfos")
for info in infos:
    iid = info["id"]
    show(f"APP INFO {iid}", info["attributes"])
    for rel in ("primaryCategory", "secondaryCategory", "primarySubcategoryOne"):
        show(rel, get(f"/v1/appInfos/{iid}/{rel}").get("data"))
    show("AGE RATING", get(f"/v1/appInfos/{iid}/ageRatingDeclaration"))
    il = all_items(f"/v1/appInfos/{iid}/appInfoLocalizations?limit=200")
    print(f"\n=== APP INFO LOCALIZATIONS: {len(il)} ===")
    for l in il:
        a = l["attributes"]
        print(f"{a['locale']:8} name={a.get('name')!r} subtitle={a.get('subtitle')!r} "
              f"privacy={a.get('privacyPolicyUrl')!r} privacyChoices={a.get('privacyChoicesUrl')!r}")

# Builds
builds = all_items(f"/v1/builds?filter[app]={aid}&sort=-uploadedDate&limit=20")
show("BUILDS", [{"id": b["id"], **{k: b["attributes"].get(k) for k in (
    "version", "uploadedDate", "processingState", "expired", "usesNonExemptEncryption",
    "minOsVersion", "buildAudienceType")}} for b in builds])
if builds:
    show("LATEST BUILD bundle info", get(f"/v1/builds/{builds[0]['id']}/buildBundles"))

# Pricing / availability / misc
show("PRICE SCHEDULE", get(f"/v1/apps/{aid}/appPriceSchedule?include=manualPrices,automaticPrices,baseTerritory"))
av = get(f"/v1/apps/{aid}/appAvailabilityV2")
show("AVAILABILITY V2", av)
if av.get("data"):
    terr = all_items(f"/v2/appAvailabilities/{av['data']['id']}/territoryAvailabilities?limit=200")
    avail = [t for t in terr if t["attributes"].get("available")]
    print(f"territories available: {len(avail)} of {len(terr)}")
show("EULA", get(f"/v1/apps/{aid}/endUserLicenseAgreement"))
show("REVIEW SUBMISSIONS", get(f"/v1/apps/{aid}/reviewSubmissions?limit=10"))
show("IAP", get(f"/v1/apps/{aid}/inAppPurchasesV2?limit=10"))
show("SUBSCRIPTION GROUPS", get(f"/v1/apps/{aid}/subscriptionGroups?limit=10"))
show("BETA REVIEW DETAIL", get(f"/v1/apps/{aid}/betaAppReviewDetail"))

# Public URLs
print("\n=== URLS ===")
for u in ("https://shcherbynaapp-ctrl.github.io/android-tv-remote-ios/",
          "https://shcherbynaapp-ctrl.github.io/android-tv-remote-ios/support/",
          "https://shcherbynaapp-ctrl.github.io/android-tv-remote-ios/privacy/"):
    try:
        with urllib.request.urlopen(u, timeout=30) as r:
            print(r.status, u)
    except Exception as e:  # noqa: BLE001
        print("FAIL", u, e)
