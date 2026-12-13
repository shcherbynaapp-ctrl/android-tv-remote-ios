#!/usr/bin/env python3
"""Frames raw simulator screenshots for the App Store.

Usage: compose.py RAW_DIR OUT_DIR
  RAW_DIR/<ui>/<n>.png   n = 1..5 (onboarding, remote, brands, devices, keyboard), 1320x2868
  OUT_DIR/<code>/<6.9|6.3>/<n>.png  (code = first code of each set in appstore/headlines.json)
"""
import functools
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont, features

HERE = os.path.dirname(os.path.abspath(__file__))
SIZES = {"6.9": (1320, 2868), "6.3": (1206, 2622)}
INTER = "/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf"
NOTO = "/usr/share/fonts/truetype/noto/NotoSans{}-Bold.ttf"
CJK = "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"
SCRIPT = {"ja": (CJK, 0), "ko": (CJK, 1), "zh-Hans": (CJK, 2), "zh-Hant": (CJK, 3),
          "ar": (NOTO.format("Arabic"), 0), "ur": (NOTO.format("Arabic"), 0), "he": (NOTO.format("Hebrew"), 0),
          "th": (NOTO.format("Thai"), 0), "hi": (NOTO.format("Devanagari"), 0), "mr": (NOTO.format("Devanagari"), 0),
          "bn": (NOTO.format("Bengali"), 0), "gu": (NOTO.format("Gujarati"), 0), "kn": (NOTO.format("Kannada"), 0),
          "ml": (NOTO.format("Malayalam"), 0), "or": ("/usr/share/fonts/truetype/lohit-oriya/Lohit-Odia.ttf", 0),
          "pa": (NOTO.format("Gurmukhi"), 0), "ta": (NOTO.format("Tamil"), 0), "te": (NOTO.format("Telugu"), 0)}
TOP, BOTTOM = (38, 22, 92), (12, 120, 150)   # deep violet -> teal
GLOW1, GLOW2 = (109, 93, 252), (34, 211, 238)


@functools.lru_cache(maxsize=None)
def background(W, H):
    bg = Image.new("RGB", (W, H))
    px = Image.linear_gradient("L").resize((W, H))
    bg = Image.composite(Image.new("RGB", (W, H), BOTTOM), Image.new("RGB", (W, H), TOP), px)
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(glow)
    d.ellipse([-W * 0.4, -H * 0.1, W * 0.9, H * 0.45], fill=GLOW1)
    d.ellipse([W * 0.3, H * 0.55, W * 1.4, H * 1.15], fill=GLOW2)
    glow = glow.filter(ImageFilter.GaussianBlur(W * 0.18))
    return Image.blend(bg, glow, 0.45)


@functools.lru_cache(maxsize=None)
def font(ui, size):
    path, idx = SCRIPT.get(ui, (INTER, 0))
    if not os.path.exists(path):
        path, idx = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 0
    engine = ImageFont.Layout.RAQM if features.check("raqm") else ImageFont.Layout.BASIC
    return ImageFont.truetype(path, size, index=idx, layout_engine=engine)


def title(img, text, ui, box_bottom):
    W = img.width
    d = ImageDraw.Draw(img)
    lines = text.split("|")
    size = int(W * 0.085)
    while True:
        f = font(ui, size)
        widths = [d.textlength(l, font=f) for l in lines]
        if max(widths) <= W * 0.86 or size < 40:
            break
        size -= 4
    gap = size * (1.28 if ui in SCRIPT else 1.14)
    total = gap * (len(lines) - 1) + size
    y = (box_bottom - total) / 2
    for l in lines:
        d.text((W / 2, y + size / 2), l, font=f, fill="white", anchor="mm")
        y += gap


def frame(ui_img, W, H):
    pw = int(W * 0.80)
    ph = int(pw * ui_img.height / ui_img.width)
    bezel = int(pw * 0.035)
    r = int(pw * 0.13)
    x0, y0 = (W - pw) // 2, int(H * 0.215)
    shadow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x0 - bezel, y0 - bezel + 30, x0 + pw + bezel, y0 + ph + bezel + 30],
                                             r + bezel, fill=150)
    shadow = shadow.filter(ImageFilter.GaussianBlur(40))
    return x0, y0, pw, ph, bezel, r, shadow


def compose(raw, text, ui, W, H):
    img = background(W, H).copy()
    x0, y0, pw, ph, bezel, r, shadow = frame(raw, W, H)
    img.paste((10, 8, 30), (0, 0), shadow)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x0 - bezel, y0 - bezel, x0 + pw + bezel, y0 + ph + bezel], r + bezel, fill=(20, 20, 26),
                        outline=(120, 110, 170), width=4)
    screen = raw.resize((pw, ph), Image.LANCZOS)
    mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, pw - 1, ph - 1], r, fill=255)
    img.paste(screen, (x0, y0), mask)
    title(img, text, ui, y0 - bezel)
    return img


def one(args):
    raw_dir, out_dir, s = args
    code = s["codes"][0]
    ui = s["ui"] if os.path.isdir(os.path.join(raw_dir, s["ui"])) else "en"
    for n, text in enumerate(s["titles"], 1):
        raw = Image.open(os.path.join(raw_dir, ui, f"{n}.png")).convert("RGB")
        for size, (W, H) in SIZES.items():
            os.makedirs(os.path.join(out_dir, code, size), exist_ok=True)
            compose(raw, text, s["ui"], W, H).save(os.path.join(out_dir, code, size, f"{n}.png"))
    return f"composed {code} ui {ui}"


def main():
    import multiprocessing
    raw_dir, out_dir = sys.argv[1], sys.argv[2]
    only = set(sys.argv[3:])
    cfg = json.load(open(os.path.join(HERE, "..", "appstore", "headlines.json")))
    jobs = [(raw_dir, out_dir, s) for s in cfg["sets"] if not only or s["codes"][0] in only]
    with multiprocessing.Pool() as pool:
        for line in pool.imap_unordered(one, jobs):
            print(line, flush=True)


if __name__ == "__main__":
    main()
