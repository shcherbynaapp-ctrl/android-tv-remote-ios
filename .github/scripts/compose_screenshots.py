#!/usr/bin/env python3
"""Builds the framed App Store screenshots for every language.

Puts each raw app screenshot into the green screen of the neon phone template
(appstore/screenshots/template.png) and writes the headline above it, using
appstore/screenshots/headlines.json. Fonts: Inter Display Bold for Latin,
Cyrillic, Greek and Vietnamese; Noto Sans for CJK, Arabic, Hebrew, Thai and
Indic scripts (Latin words inside them fall back to Inter). Long headlines get
a smaller font so that nothing is cut.

Usage: compose_screenshots.py UI_DIR OUT_DIR [code ...]
  UI_DIR/<ui language>/<n>_<scene>.png  raw simulator screenshots
  UI_DIR/ipad/<ui language>/<n>_<scene>.png  raw iPad screenshots (optional)
  OUT_DIR/<locale>/<size>/<n>.png       result, size = 6.9 (1320x2868), 6.3 (1206x2622)
                                        ipad13 (2064x2752) and duo (2007x2853)
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, features

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SCENES = ["remote", "touchpad", "more", "pairing", "devices"]
SIZES = {"6.9": (1320, 2868), "6.3": (1206, 2622)}

INTER = "/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf"
NOTO = "/usr/share/fonts/truetype/noto/NotoSans{}-Bold.ttf"
CJK = "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"
FONTS = {  # script -> (file, ttc index, right-to-left)
    "latin": (INTER, 0, False),
    "cjk-jp": (CJK, 0, False), "cjk-kr": (CJK, 1, False),
    "cjk-sc": (CJK, 2, False), "cjk-tc": (CJK, 3, False),
    "arabic": (NOTO.format("Arabic"), 0, True), "hebrew": (NOTO.format("Hebrew"), 0, True),
    "thai": (NOTO.format("Thai"), 0, False), "devanagari": (NOTO.format("Devanagari"), 0, False),
    "bengali": (NOTO.format("Bengali"), 0, False), "gujarati": (NOTO.format("Gujarati"), 0, False),
    "kannada": (NOTO.format("Kannada"), 0, False), "malayalam": (NOTO.format("Malayalam"), 0, False),
    # Noto Sans Oriya from Ubuntu breaks vowel signs, Lohit Odia shapes them right.
    "oriya": ("/usr/share/fonts/truetype/lohit-oriya/Lohit-Odia.ttf", 0, False), "gurmukhi": (NOTO.format("Gurmukhi"), 0, False),
    "tamil": (NOTO.format("Tamil"), 0, False), "telugu": (NOTO.format("Telugu"), 0, False),
}
# Scripts with tall marks above/below the letters need more space between lines.
LINE_GAP = {"latin": 1.16, "cjk-jp": 1.22, "cjk-kr": 1.22, "cjk-sc": 1.22, "cjk-tc": 1.22}
# Regular-weight fonts get a thin outline so they look as bold as the others.
STROKE = {"oriya": 0.03}
NEUTRAL = set(" .,!?'’-:;‌‍")

_cmaps = {}


def cmap(path, index):
    key = (path, index)
    if key not in _cmaps:
        from fontTools.ttLib import TTFont
        _cmaps[key] = set(TTFont(path, fontNumber=index).getBestCmap())
    return _cmaps[key]


class Frame:
    """Template scaled to one output size, with the green screen area found."""

    def __init__(self, template, size):
        W, H = size
        bg = template.resize((W, round(template.height * W / template.width)), Image.LANCZOS)
        if bg.height < H:
            canvas = Image.new("RGB", (W, H), bg.getpixel((W // 2, 2)))
            canvas.paste(bg, (0, H - bg.height))
            bg = canvas
        else:
            bg = bg.crop((0, bg.height - H, W, bg.height))
        a = np.asarray(bg).astype(int)
        green = (a[:, :, 1] > 180) & (a[:, :, 0] < 120) & (a[:, :, 2] < 120)
        ys, xs = np.where(green)
        self.box = (xs.min(), ys.min(), xs.max(), ys.max())
        self.mask = Image.fromarray((green * 255).astype("uint8")) \
            .filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1))
        self.bg, self.W, self.H = bg, W, H

    def compose(self, ui, title, script):
        x0, y0, x1, y1 = self.box
        layer = Image.new("RGB", (self.W, self.H))
        layer.paste(ui.resize((x1 - x0 + 1, y1 - y0 + 1), Image.LANCZOS), (x0, y0))
        out = Image.composite(layer, self.bg, self.mask)
        draw_title(out, title, script, top_limit=y0)
        return out


class IPadFrame:
    """Neon tablet drawn in code in the same style as the phone template.

    iPad 13": 2064x2752. iPhone Duo (unfolded): 2007x2853 with a fold line."""

    def __init__(self, size=(2064, 2752), sw=1520, fold=False):
        W, H = size
        self.W, self.H = W, H
        sh = round(sw * 4 / 3)                      # iPad screen shots are 3:4
        bez, rim = 44, 10
        self.box = ((W - sw) // 2, H - sh - bez - 120, (W - sw) // 2 + sw - 1, H - bez - 120 - 1)
        x0, y0, x1, y1 = self.box
        ys, xs = np.mgrid[0:H, 0:W].astype(np.float32)
        # Dark background with a magenta glow on the left and a cyan one on the right.
        bg = np.zeros((H, W, 3), np.float32) + np.array([5, 4, 10], np.float32)
        cy = (y0 + y1) / 2
        for cx, col in ((x0 - 60, (190, 30, 200)), (x1 + 60, (20, 150, 220))):
            d = np.exp(-(((xs - cx) / (W * 0.33)) ** 2 + ((ys - cy) / (H * 0.42)) ** 2))
            bg += d[..., None] * np.array(col, np.float32) * 0.42
        # Colour across the width: magenta on the left, cyan on the right.
        t = np.clip((xs - x0) / max(1, x1 - x0), 0, 1)[..., None]
        neon = (1 - t) * np.array([255, 50, 230], np.float32) + t * np.array([60, 200, 255], np.float32)

        def rrect(box, r):
            img = Image.new("L", (W, H), 0)
            ImageDraw.Draw(img).rounded_rectangle(box, radius=r, fill=255)
            return img

        body_box = (x0 - bez, y0 - bez, x1 + bez, y1 + bez)
        body = rrect(body_box, 120)
        inner = rrect((body_box[0] + rim, body_box[1] + rim, body_box[2] - rim, body_box[3] - rim), 112)
        ring = np.asarray(body, np.float32) / 255 - np.asarray(inner, np.float32) / 255
        glow = np.zeros((H, W), np.float32)
        ring_img = Image.fromarray((np.clip(ring, 0, 1) * 255).astype("uint8"))
        for radius, k in ((18, 1.4), (60, 1.6), (140, 1.2)):
            glow += np.asarray(ring_img.filter(ImageFilter.GaussianBlur(radius)), np.float32) / 255 * k
        bg += np.clip(glow, 0, 1.2)[..., None] * neon * 0.85
        b = np.asarray(body, np.float32)[..., None] / 255
        bg = bg * (1 - b) + b * np.array([10, 10, 14], np.float32)          # black bezel
        bg += np.clip(ring, 0, 1)[..., None] * (neon * 0.55 + 110)            # bright metal rim
        bg = Image.fromarray(np.clip(bg, 0, 255).astype("uint8"))
        self.fold = fold
        cam = ImageDraw.Draw(bg)
        cx = (x0 + x1) // 2
        cam.ellipse((cx - 9, y0 - bez // 2 - 9, cx + 9, y0 - bez // 2 + 9), fill=(28, 30, 40))
        self.bg = bg
        self.mask = rrect(self.box, 52).filter(ImageFilter.GaussianBlur(1))

    def compose(self, ui, title, script):
        x0, y0, x1, y1 = self.box
        layer = Image.new("RGB", (self.W, self.H))
        layer.paste(ui.resize((x1 - x0 + 1, y1 - y0 + 1), Image.LANCZOS), (x0, y0))
        out = Image.composite(layer, self.bg, self.mask)
        if self.fold:  # soft crease in the middle of the unfolded screen
            cx = (x0 + x1) // 2
            crease = Image.new("L", (self.W, self.H), 0)
            ImageDraw.Draw(crease).rectangle((cx - 3, y0, cx + 3, y1), fill=70)
            crease = crease.filter(ImageFilter.GaussianBlur(6))
            out = Image.composite(Image.new("RGB", out.size, (0, 0, 0)), out, crease)
        draw_title(out, title, script, top_limit=y0 - 30, base=150)
        return out


def runs(text, script):
    """Splits a line into pieces drawn with the script font or with Inter."""
    path, index, _ = FONTS[script]
    have = cmap(path, index)
    pieces = []
    for ch in text:
        own = ord(ch) in have
        if ch == " ":
            # A space is its own piece, so right-to-left lines can be reordered by pieces.
            pieces.append([own, ch, "space"])
            continue
        if ch in NEUTRAL and pieces and pieces[-1][2] is None \
                and ord(ch) in cmap(*((path, index) if pieces[-1][0] else (INTER, 0))):
            pieces[-1][1] += ch
            continue
        if not own and ord(ch) not in cmap(INTER, 0):
            raise SystemExit(f"No font has the character {ch!r} (U+{ord(ch):04X}) in {text!r}")
        if pieces and pieces[-1][0] == own and pieces[-1][2] is None:
            pieces[-1][1] += ch
        else:
            pieces.append([own, ch, None])
    return [(own, piece) for own, piece, _ in pieces]


def measure_line(text, script, size):
    path, index, rtl = FONTS[script]
    main = ImageFont.truetype(path, size, index=index)
    inter = ImageFont.truetype(INTER, size)
    parts = []
    for own, piece in runs(text, script):
        font = main if own else inter
        direction = "rtl" if (rtl and own) else "ltr"
        kw = {"direction": direction} if features.check("raqm") else {}
        width = font.getlength(piece, **kw)
        if own and script in STROKE:
            kw = dict(kw, stroke_width=max(1, round(size * STROKE[script])))
        parts.append((font, piece, kw, width))
    if rtl:
        parts.reverse()  # right-to-left line: first piece goes on the right
    return parts, sum(p[3] for p in parts)


def draw_title(img, title, script, top_limit, base=None):
    W = img.width
    lines = title.split("|")
    gap = LINE_GAP.get(script, 1.42)
    max_w = W - 2 * round(W * 0.075)
    size = base or round(110 * W / 1206)
    while True:
        laid = [measure_line(l, script, size) for l in lines]
        block = size * gap * (len(lines) - 1) + size
        if max(w for _, w in laid) <= max_w and block <= top_limit * 0.82:
            break
        size -= 2
        if size < 40:
            raise SystemExit(f"Headline does not fit: {title!r}")
    d = ImageDraw.Draw(img)
    # Measure the real ink box to center the block between the top and the phone.
    tmp = Image.new("L", (W, top_limit), 0)
    td = ImageDraw.Draw(tmp)
    first_base = size

    def render(drawer, offset):
        for i, (parts, width) in enumerate(laid):
            x = (W - width) / 2
            y = offset + i * size * gap
            for font, piece, kw, w in parts:
                fill = 255 if drawer is td else "white"
                drawer.text((x, y), piece, font=font, fill=fill, anchor="ls",
                            stroke_fill=fill if "stroke_width" in kw else None, **kw)
                x += w

    render(td, first_base)
    top, bottom = tmp.getbbox()[1], tmp.getbbox()[3]
    shift = (top_limit - (bottom - top)) / 2 - top
    render(d, first_base + shift)


def main():
    ui_dir, out_dir = sys.argv[1], sys.argv[2]
    only = set(sys.argv[3:])
    cfg = json.load(open(os.path.join(ROOT, "appstore", "screenshots", "headlines.json")))
    template = Image.open(os.path.join(ROOT, "appstore", "screenshots", "template.png")).convert("RGB")
    frames = {name: Frame(template, size) for name, size in SIZES.items()}
    done, tablets = 0, None
    for s in cfg["sets"]:
        code = s["codes"][0]
        if only and not only & set(s["codes"]):
            continue
        ui_lang = s["ui"] if os.path.isdir(os.path.join(ui_dir, s["ui"])) else "en"
        for n, scene in enumerate(SCENES, 1):
            ui = Image.open(os.path.join(ui_dir, ui_lang, f"{n}_{scene}.png")).convert("RGB")
            for name, frame in frames.items():
                path = os.path.join(out_dir, code, name)
                os.makedirs(path, exist_ok=True)
                frame.compose(ui, s["titles"][n - 1], s["font"]).save(os.path.join(path, f"{n}.png"))
        ipad_lang = s["ui"] if os.path.isdir(os.path.join(ui_dir, "ipad", s["ui"])) else "en"
        if os.path.isdir(os.path.join(ui_dir, "ipad", ipad_lang)):
            # iPhone Duo unfolded shows the same two-column layout as the iPad.
            tablets = tablets or {"ipad13": IPadFrame(), "duo": IPadFrame((2007, 2853), sw=1460, fold=True)}
            for name, frame in tablets.items():
                path = os.path.join(out_dir, code, name)
                os.makedirs(path, exist_ok=True)
                for n, scene in enumerate(SCENES, 1):
                    ui = Image.open(os.path.join(ui_dir, "ipad", ipad_lang, f"{n}_{scene}.png")).convert("RGB")
                    if ui.width > ui.height:
                        ui = ui.rotate(90, expand=True)
                    frame.compose(ui, s["titles"][n - 1], s["font"]).save(os.path.join(path, f"{n}.png"))
        done += 1
        print(f"✓ {code} (UI: {ui_lang})")
    print(f"{done} languages")


if __name__ == "__main__":
    main()
