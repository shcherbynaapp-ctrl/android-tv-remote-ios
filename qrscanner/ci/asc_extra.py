#!/usr/bin/env python3
"""QR Scanner extras for App Store Connect.

  bundle   registers the bundle ID (proves it is free), checks the app record and name.
  appinfo  category, age rating, content rights (things asc_setup.py does not do).
Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID
"""
import json
import os
import sys
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".github", "scripts"))
from asc_localize import all_items, call  # noqa: E402

BUNDLE = os.environ["BUNDLE_ID"]
LOCALES = json.load(open(os.path.join(os.path.dirname(__file__), "..", "appstore", "locales.json")))


def store_names(term):
    url = "https://itunes.apple.com/search?" + urllib.parse.urlencode(
        {"term": term, "entity": "software", "country": "us", "limit": 200})
    try:
        with urllib.request.urlopen(url, timeout=30) as r:
            return [a["trackName"] for a in json.load(r)["results"]]
    except Exception as e:  # noqa: BLE001
        print("iTunes search failed:", e)
        return []


def bundle():
    found = call("GET", f"/bundleIds?filter[identifier]={BUNDLE}")["data"]
    found = [b for b in found if b["attributes"]["identifier"] == BUNDLE]
    if found:
        print(f"RESULT bundle: {BUNDLE} already registered in this team")
    else:
        try:
            call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
                "identifier": BUNDLE, "name": "QR Scanner", "platform": "IOS"}}})
            print(f"RESULT bundle: {BUNDLE} registered now")
        except RuntimeError as e:
            print(f"RESULT bundle: {BUNDLE} NOT available: {e}")
            sys.exit(1)
    apps = call("GET", f"/apps?filter[bundleId]={BUNDLE}")["data"]
    print("RESULT app record:", f"exists, Apple ID {apps[0]['id']}" if apps else "missing (create it in App Store Connect)")
    name = LOCALES["name"]
    taken = [n for n in store_names(name) if n.strip().lower() == name.lower()]
    print(f"RESULT name '{name}':", "TAKEN on the US store" if taken else "no exact match on the US store")


def appinfo():
    app = call("GET", f"/apps?filter[bundleId]={BUNDLE}")["data"][0]
    aid = app["id"]
    call("PATCH", f"/apps/{aid}", {"data": {"type": "apps", "id": aid,
         "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
    print("RESULT content rights: no third-party content")
    infos = all_items(f"/apps/{aid}/appInfos")
    info = infos[0]
    for i in infos:
        if (i["attributes"].get("state") or "") not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE"):
            info = i
    call("PATCH", f"/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"], "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "UTILITIES"}},
        "secondaryCategory": {"data": {"type": "appCategories", "id": "PRODUCTIVITY"}}}}})
    print("RESULT category: Utilities / Productivity")
    decl = call("GET", f"/appInfos/{info['id']}/ageRatingDeclaration")["data"]
    have = decl["attributes"]
    freq = {"alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "medicalOrTreatmentInformation",
            "profanityOrCrudeHumor", "sexualContentGraphicAndNudity", "sexualContentOrNudity", "horrorOrFearThemes",
            "matureOrSuggestiveThemes", "violenceCartoonOrFantasy", "violenceRealistic",
            "violenceRealisticProlongedGraphicOrSadistic", "gunsOrOtherWeapons"}
    flags = {"gambling", "unrestrictedWebAccess", "lootBox", "advertising", "ageAssurance", "healthOrWellnessTopics",
             "messagingAndChat", "parentalControls", "userGeneratedContent"}
    attrs = {k: "NONE" for k in freq if k in have}
    attrs.update({k: False for k in flags if k in have})
    unknown = [k for k, v in have.items() if k not in attrs and v is None]
    try:
        call("PATCH", f"/ageRatingDeclarations/{decl['id']}", {"data": {
            "type": "ageRatingDeclarations", "id": decl["id"], "attributes": attrs}})
        print("RESULT age rating: all answers None/No")
    except RuntimeError as e:
        print("age rating batch failed, trying one by one:", e)
        for k, v in attrs.items():
            try:
                call("PATCH", f"/ageRatingDeclarations/{decl['id']}", {"data": {
                    "type": "ageRatingDeclarations", "id": decl["id"], "attributes": {k: v}}})
            except RuntimeError as e2:
                print(f"RESULT age rating field {k} failed: {e2}")
    if unknown:
        print("RESULT age rating fields still empty:", unknown)


def names():
    for name in open(os.path.join(os.path.dirname(__file__), "names.txt")).read().splitlines():
        if not name.strip():
            continue
        found = store_names(name)
        taken = [n for n in found if n.strip().lower() == name.strip().lower()]
        close = [n for n in found if name.strip().lower()[:18] in n.lower()][:3]
        print(f"RESULT name '{name}' ({len(name)}):", "TAKEN" if taken else "free on US store", close)


if __name__ == "__main__":
    {"bundle": bundle, "appinfo": appinfo, "names": names}[sys.argv[1]]()
