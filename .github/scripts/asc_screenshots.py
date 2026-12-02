#!/usr/bin/env python3
"""Uploads the framed screenshots to App Store Connect for every language.

For each language of the editable app version it replaces the iPhone 6.9"
screenshots (APP_IPHONE_67, 1320x2868), the iPhone 6.3" ones (APP_IPHONE_61,
1206x2622) and the iPad 13" ones (APP_IPAD_PRO_3GEN_129, 2064x2752) with the
5 images made by compose_screenshots.py. Other sizes are not touched. Languages are matched by the
codes in appstore/screenshots/headlines.json.

Usage: asc_screenshots.py SHOTS_DIR   (SHOTS_DIR/<locale>/<6.9|6.3>/<n>.png)
Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID, ONLY (optional, comma-separated codes)
"""
import concurrent.futures
import hashlib
import json
import os
import sys
import time
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_localize import EDITABLE, all_items, call, state  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
DISPLAY = {"6.9": "APP_IPHONE_67", "6.3": "APP_IPHONE_61", "ipad13": "APP_IPAD_PRO_3GEN_129",
           "duo": "APP_IPHONE_DUO"}
# iPhone Duo is not in Apple's published API spec yet; these names are tried in order.
DUO_NAMES = ["APP_IPHONE_DUO", "APP_IPHONE_FOLD", "APP_IPHONE_FOLDABLE", "APP_IPHONE_80", "APP_IPHONE_78"]
OPTIONAL = {"ipad13", "duo"}  # a failure here is reported but does not fail the run


def put(op, data):
    req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]],
                                 method=op["method"])
    for h in op.get("requestHeaders") or []:
        req.add_header(h["name"], h["value"])
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=120):
                return
        except Exception:  # noqa: BLE001 - retry any network error
            if attempt == 3:
                raise
            time.sleep(3 * (attempt + 1))


def upload_one(set_id, path):
    data = open(path, "rb").read()
    res = call("POST", "/appScreenshots", {"data": {
        "type": "appScreenshots",
        "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})
    shot = res["data"]
    for op in shot["attributes"]["uploadOperations"]:
        put(op, data)
    call("PATCH", f"/appScreenshots/{shot['id']}", {"data": {
        "type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    return shot["id"]


def replace_set(loc_id, sets, display, files):
    names = DUO_NAMES if display == "APP_IPHONE_DUO" else [display]
    set_id = next((sets[n] for n in names if n in sets), None)
    if not set_id and display == "APP_IPHONE_DUO":
        set_id = next((v for k, v in sets.items() if "DUO" in k or "FOLD" in k), None)
    last = None
    for name in ([] if set_id else names):
        try:
            set_id = call("POST", "/appScreenshotSets", {"data": {
                "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": name},
                "relationships": {"appStoreVersionLocalization": {
                    "data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}})["data"]["id"]
            break
        except RuntimeError as e:
            last = e
    if not set_id:
        raise last
    for old in all_items(f"/appScreenshotSets/{set_id}/appScreenshots?limit=50"):
        call("DELETE", f"/appScreenshots/{old['id']}")
    ids = [upload_one(set_id, f) for f in files]
    call("PATCH", f"/appScreenshotSets/{set_id}/relationships/appScreenshots",
         {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
    return set_id


def do_locale(loc, folder):
    locale = loc["attributes"]["locale"]
    sets = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in
            all_items(f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?limit=50")}
    notes, errors, warnings = [], [], []
    print(f"{locale}: existing sets {sorted(sets)}", flush=True)
    sizes = os.environ.get("ONLY_SIZES", "").split() or list(DISPLAY)
    for size, display in DISPLAY.items():
        if size not in sizes:
            continue
        files = [os.path.join(folder, size, f"{n}.png") for n in range(1, 6)]
        if not all(os.path.exists(f) for f in files):
            if size not in OPTIONAL:
                errors.append(f"{size}: no files")
            continue
        try:
            replace_set(loc["id"], sets, display, files)
            notes.append({"ipad13": 'iPad 13"', "duo": "iPhone Duo"}.get(size, f'{size}"'))
        except RuntimeError as e:
            (warnings if size in OPTIONAL else errors).append(f"{size}: {e}")
    return locale, notes, errors, warnings


def main():
    shots = sys.argv[1]
    cfg = json.load(open(os.path.join(ROOT, "appstore", "screenshots", "headlines.json")))
    by_code = {c: s["codes"][0] for s in cfg["sets"] for c in s["codes"]}
    only = {x.strip() for x in os.environ.get("ONLY", "").split(",") if x.strip()}
    bundle = os.environ.get("BUNDLE_ID") or "com.mi.tvremote"

    apps = call("GET", f"/apps?filter[bundleId]={bundle}")["data"]
    if not apps:
        sys.exit(f"::error::App with bundle ID {bundle} not found in App Store Connect")
    versions = all_items(f"/apps/{apps[0]['id']}/appStoreVersions?filter[platform]=IOS&limit=50")
    editable = [v for v in versions if state(v) in EDITABLE]
    if not editable:
        sys.exit("::error::No editable app version (Prepare for Submission). Create a new version first.")
    version = editable[0]
    print(f"Version {version['attributes']['versionString']} — {state(version)}")

    locs = all_items(f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=200")
    jobs, skipped = [], []
    for loc in locs:
        code = loc["attributes"]["locale"]
        folder_code = by_code.get(code)
        if only and code not in only and folder_code not in only:
            continue
        if not folder_code or not os.path.isdir(os.path.join(shots, folder_code)):
            skipped.append(code)
            continue
        jobs.append((loc, os.path.join(shots, folder_code)))
    print(f"Uploading {len(jobs)} languages")

    ok, failed, warned = [], [], []
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        for locale, notes, errors, warnings in pool.map(lambda j: do_locale(*j), jobs):
            if notes:
                ok.append(f"{locale}: {', '.join(notes)}")
                print(f"✓ {locale}: {', '.join(notes)}", flush=True)
            for e in errors:
                failed.append(f"{locale} {e}")
                print(f"✗ {locale} {e}", flush=True)
            for w in warnings:
                warned.append(f"{locale} {w}")
                print(f"! {locale} {w}", flush=True)

    report = ["## App Store screenshots", f"Languages uploaded: **{len(ok)}**", ""]
    report += [f"- ✓ {x}" for x in ok]
    if skipped:
        report += ["", "Languages in App Store Connect without screenshots here: " + ", ".join(skipped)]
    if warned:
        report += ["", "### Not uploaded (iPad / iPhone Duo)"] + [f"- ! {x}" for x in warned]
    if failed:
        report += ["", "### Problems"] + [f"- ✗ {x}" for x in failed]
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        open(os.environ["GITHUB_STEP_SUMMARY"], "a").write("\n".join(report) + "\n")
    print(f"\n{len(ok)} languages uploaded, {len(failed)} problems, {len(warned)} iPad/Duo warnings")
    if not ok or failed:
        sys.exit(1)


if __name__ == "__main__":
    main()
