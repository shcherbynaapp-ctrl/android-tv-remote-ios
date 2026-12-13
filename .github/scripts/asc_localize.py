#!/usr/bin/env python3
"""Uploads App Store texts for many languages through the App Store Connect API.

For every language in appstore/locales.json it creates (or updates) the
localization of the editable app version (Promotional Text, Description,
Keywords, What's New, Support URL, Marketing URL) and of App Information (Name, Subtitle,
Privacy Policy URL). Languages that already exist are updated, never deleted.

A language may set its own "name"; otherwise the top-level name is used.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID, ONLY (optional,
comma-separated language names or codes), SKIP_APP_INFO=1 to leave Name/Subtitle.
A language that lists only some fields (the ten first languages list only
keywords) updates only those fields and leaves Name/Subtitle as they are.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com/v1"
EDITABLE = {
    "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED",
    "WAITING_FOR_REVIEW", "INVALID_BINARY", "DEVELOPER_REMOVED_FROM_SALE",
}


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
        for attempt in range(4):
            try:
                with urllib.request.urlopen(req, timeout=60) as r:
                    raw = r.read()
                    return json.loads(raw) if raw else {}
            except urllib.error.HTTPError:
                raise
            except (TimeoutError, urllib.error.URLError, ConnectionError):
                # Apple's API sometimes stalls; a POST is not repeated, it could create a duplicate.
                if method == "POST" or attempt == 3:
                    raise
                time.sleep(5 * (attempt + 1))
    except urllib.error.HTTPError as e:
        msg = e.read().decode(errors="replace")
        try:
            errs = json.loads(msg).get("errors", [])
            msg = "; ".join(f"{x.get('title')}: {x.get('detail')}" for x in errs) or msg
        except ValueError:
            pass
        raise RuntimeError(f"HTTP {e.code}: {msg}") from None


def all_items(path):
    items, url = [], path
    while url:
        res = call("GET", url)
        items += res.get("data", [])
        url = res.get("links", {}).get("next")
    return items


def state(obj):
    a = obj["attributes"]
    return a.get("appVersionState") or a.get("appStoreState") or a.get("state") or ""


def upsert(kind, parent_rel, parent_type, parent_id, existing, codes, attrs):
    """Creates the localization with the first accepted locale code, or updates it."""
    for code in codes:
        if code in existing:
            call("PATCH", f"/{kind}/{existing[code]}",
                 {"data": {"type": kind, "id": existing[code], "attributes": attrs}})
            return f"updated ({code})"
    last = None
    for code in codes:
        try:
            res = call("POST", f"/{kind}", {"data": {
                "type": kind, "attributes": dict(attrs, locale=code),
                "relationships": {parent_rel: {"data": {"type": parent_type, "id": parent_id}}}}})
            existing[code] = res["data"]["id"]
            return f"added ({code})"
        except RuntimeError as e:
            last = e
    raise last


def marketing_version():
    root = os.path.join(os.path.dirname(__file__), "..", "..")
    try:
        text = open(os.environ.get("PBXPROJ") or os.path.join(root, "TVRemote.xcodeproj", "project.pbxproj")).read()
    except OSError:
        return None
    import re
    found = re.findall(r"MARKETING_VERSION[ =:]+\"?([0-9.]+)", text)
    return found[0] if found else None


def main():
    cfg = json.load(open(os.environ.get("LOCALES") or os.path.join(os.path.dirname(__file__), "..", "..", "appstore", "locales.json")))
    only = {x.strip().lower() for x in os.environ.get("ONLY", "").split(",") if x.strip()}
    bundle = os.environ.get("BUNDLE_ID") or "com.atv.universalremote"

    apps = call("GET", f"/apps?filter[bundleId]={bundle}")["data"]
    if not apps:
        sys.exit(f"::error::App with bundle ID {bundle} not found in App Store Connect")
    app_id = apps[0]["id"]

    versions = all_items(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=50")
    editable = [v for v in versions if state(v) in EDITABLE]
    if not editable:
        # No version being prepared: create the one the project builds (MARKETING_VERSION),
        # so the texts go into the next update and never into the live version.
        wanted = marketing_version()
        if wanted and wanted not in {v["attributes"]["versionString"] for v in versions}:
            res = call("POST", "/appStoreVersions", {"data": {
                "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": wanted},
                "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
            print(f"Created version {wanted}")
            editable = [res["data"]]
    if not editable:
        sys.exit("::error::No version in preparation in App Store Connect: create one (+ Version) and run again")
    version = editable[0]
    print(f"Version {version['attributes']['versionString']} — {state(version)}")
    ver_loc = {l["attributes"]["locale"]: l["id"] for l in
               all_items(f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=200")}

    selected = [loc for loc in cfg["locales"] if not only or loc["language"].lower() in only
                or only & {c.lower() for c in loc["codes"]}]

    ok, failed, notes = [], [], {}
    for loc in selected:
        lang = loc["language"]
        try:
            # A language that only lists some fields (e.g. just keywords) updates only those,
            # so texts written by hand in App Store Connect are kept.
            full = "description" in loc
            attrs = {k: loc[k] for k in ("promotionalText", "description", "keywords", "whatsNew") if k in loc}
            if full:
                attrs.update(supportUrl=cfg["supportUrl"], marketingUrl=cfg["marketingUrl"])
            r = upsert("appStoreVersionLocalizations", "appStoreVersion", "appStoreVersions",
                       version["id"], ver_loc, loc["codes"], attrs)
            notes[lang] = [f"texts {r}"]
            ok.append(lang)
        except RuntimeError as e:
            failed.append(f"{lang}: texts — {e}")
            print(f"✗ {lang}: texts — {e}")

    if os.environ.get("SKIP_APP_INFO") != "1":
        # Adding a version language makes Apple create its App Information
        # language too, so read the list only after the texts are saved.
        infos = all_items(f"/apps/{app_id}/appInfos")
        live = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "ACCEPTED"}
        info = next((i for i in infos if state(i) not in live), infos[0])
        print(f"App Information — {state(info)}")
        info_loc = {l["attributes"]["locale"]: l["id"] for l in
                    all_items(f"/appInfos/{info['id']}/appInfoLocalizations?limit=200")}
        for loc in selected:
            lang = loc["language"]
            if lang not in notes or "subtitle" not in loc:
                continue
            names = [loc.get("name") or cfg["name"]] + loc.get("nameAlts", [])
            for i, name in enumerate(names):
                try:
                    r = upsert("appInfoLocalizations", "appInfo", "appInfos", info["id"], info_loc,
                               loc["codes"], {"name": name, "subtitle": loc["subtitle"],
                                              "privacyPolicyUrl": cfg["privacyPolicyUrl"]})
                    notes[lang].append(f"name/subtitle {r}" + (f" (name: {name})" if i else ""))
                    break
                except RuntimeError as e:
                    if "already being used" in str(e) and i + 1 < len(names):
                        continue
                    failed.append(f"{lang}: name/subtitle — {str(e)[:160]}")
                    notes[lang].append(f"name/subtitle NOT saved: {str(e)[:160]}")
                    break

    for lang in ok:
        print(f"✓ {lang}: " + ", ".join(notes[lang]))

    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    report = [f"## App Store localizations", f"Saved: **{len(ok)}**", ""]
    report += [f"- ✓ {x}" for x in ok]
    if failed:
        report += ["", "### Problems"] + [f"- ✗ {x}" for x in failed]
    if summary:
        open(summary, "a").write("\n".join(report) + "\n")
    print(f"\nSaved {len(ok)} languages, {len(failed)} problems")
    if not ok:
        sys.exit(1)


if __name__ == "__main__":
    main()
