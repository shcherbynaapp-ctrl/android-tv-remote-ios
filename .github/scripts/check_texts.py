#!/usr/bin/env python3
"""Checks App Store texts and screenshot headlines before they are uploaded.

appstore/locales.json: name and subtitle <= 30, keywords <= 100, promotional
text <= 170, description <= 4000 characters; keywords without spaces after
commas, without repeats, without words already in the name or subtitle, and
without brand names (App Store rule 2.3.7); no old app name anywhere.
appstore/screenshots/headlines.json: 5 headlines for every language.
Exit code 1 if anything is wrong.
"""
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
BRANDS = {"android", "google", "xiaomi", "mi", "mibox", "sony", "tcl", "philips", "hisense", "samsung", "lg",
          "roku", "fire", "firetv", "chromecast", "nvidia", "shield", "youtube", "netflix", "apple", "amazon",
          "安卓", "谷歌", "гугл", "андроид", "андроїд", "アンドロイド", "안드로이드", "구글"}
OLD = re.compile(r"mi remote|neonix|xiaomi-tv-remote", re.I)


def words(text):
    return {w for w in re.split(r"[\s,:;/&·・()]+", text.lower()) if w}


def main():
    cfg = json.load(open(os.path.join(ROOT, "appstore", "locales.json")))
    pbx = open(os.path.join(ROOT, "TVRemote.xcodeproj", "project.pbxproj"), encoding="utf-8").read()
    version = re.search(r"MARKETING_VERSION = ([0-9.]+);", pbx).group(1)
    errors = []
    if OLD.search(json.dumps(cfg, ensure_ascii=False)):
        errors.append("locales.json still mentions the old app")
    for loc in cfg["locales"]:
        code = loc["codes"][0]
        name = loc.get("name") or cfg["name"]
        limits = {"name": (name, 30), "subtitle": (loc.get("subtitle", ""), 30),
                  "keywords": (loc.get("keywords", ""), 100),
                  "promotionalText": (loc.get("promotionalText", ""), 170),
                  "description": (loc.get("description", ""), 4000)}
        for field, (value, limit) in limits.items():
            if not value:
                errors.append(f"{code}: {field} is empty")
            elif len(value) > limit:
                errors.append(f"{code}: {field} is {len(value)} > {limit}")
        if version == "1.0":
            if "whatsNew" in loc:
                errors.append(f"{code}: whatsNew is not allowed for version 1.0")
        elif not loc.get("whatsNew"):
            errors.append(f"{code}: whatsNew is empty (required for an update)")
        elif len(loc["whatsNew"]) > 4000:
            errors.append(f"{code}: whatsNew is {len(loc['whatsNew'])} > 4000")
        kw = loc.get("keywords", "")
        parts = kw.split(",")
        if any(p != p.strip() or not p for p in parts):
            errors.append(f"{code}: keywords have spaces around commas or empty items")
        if len(set(parts)) != len(parts):
            errors.append(f"{code}: repeated keywords")
        taken = words(name) | words(loc.get("subtitle", ""))
        kw_words = words(kw.replace(",", " "))
        if kw_words & taken:
            errors.append(f"{code}: keywords repeat the name/subtitle: {sorted(kw_words & taken)}")
        if kw_words & BRANDS:
            errors.append(f"{code}: brand names in keywords: {sorted(kw_words & BRANDS)}")
        print(f"{code:8} name {len(name):2}/30  subtitle {len(loc.get('subtitle', '')):2}/30  "
              f"keywords {len(kw):3}/100  promo {len(loc.get('promotionalText', '')):3}/170  "
              f"description {len(loc.get('description', '')):4}/4000")

    shots = json.load(open(os.path.join(ROOT, "appstore", "screenshots", "headlines.json")))
    for s in shots["sets"]:
        if len(s["titles"]) != 5 or not all(t.strip() for t in s["titles"]):
            errors.append(f"headlines {s['codes'][0]}: need 5 non-empty titles")
        if OLD.search(" ".join(s["titles"])) or "xiaomi" in " ".join(s["titles"]).lower():
            errors.append(f"headlines {s['codes'][0]}: mentions the old app or Xiaomi")
    print(f"{len(cfg['locales'])} App Store languages, {len(shots['sets'])} screenshot languages")
    for e in errors:
        print("::error::" + e)
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
