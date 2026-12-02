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
  UI_DIR/{ipad,duo-outer,duo-inner}/<ui language>/<n>_<scene>.png  raw iPad and
                                        iPhone Duo screens (optional)
  OUT_DIR/<locale>/<size>/<n>.png       result, size = 6.9 (1320x2868), 6.3 (1206x2622)
                                        ipad13 (2064x2752), duo-closed (1398x2034), duo-open (2007x2853)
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

    def __init__(self, template, size, keep_aspect=False, title_base=None):
        W, H = size
        self.keep_aspect, self.title_base = keep_aspect, title_base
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
        # A lighter band inside the green screen (the fold of an open foldable) is kept as a soft highlight.
        band = green & (a[:, :, 0] > 30)
        self.crease = Image.fromarray((band * 25).astype("uint8")).filter(ImageFilter.GaussianBlur(4)) \
            if band.sum() > 0.01 * green.sum() else None
        self.bg, self.W, self.H = bg, W, H

    def fit(self, ui):
        """Scales the screen shot to the green area; tablets and foldables keep proportions (cover + center crop)."""
        x0, y0, x1, y1 = self.box
        w, h = x1 - x0 + 1, y1 - y0 + 1
        if not self.keep_aspect:
            return ui.resize((w, h), Image.LANCZOS)
        k = max(w / ui.width, h / ui.height)
        big = ui.resize((round(ui.width * k), round(ui.height * k)), Image.LANCZOS)
        left, top = (big.width - w) // 2, (big.height - h) // 2
        return big.crop((left, top, left + w, top + h))

    def compose(self, ui, title, script):
        x0, y0, x1, y1 = self.box
        layer = Image.new("RGB", (self.W, self.H))
        layer.paste(self.fit(ui), (x0, y0))
        out = Image.composite(layer, self.bg, self.mask)
        if self.crease is not None:
            out = Image.composite(Image.new("RGB", out.size, (255, 255, 255)), out, self.crease)
        top = min(y0, int(np.argmax(np.asarray(self.bg.convert("L"))[:, self.W // 2] > 60)) or y0)
        draw_title(out, title, script, top_limit=top - round(self.H * 0.01), base=self.title_base)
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
    done = 0
    shots = os.path.join(ROOT, "appstore", "screenshots")

    def tpl(name):
        return Image.open(os.path.join(shots, name)).convert("RGB")
    # output folder -> (raw screens folder in UI_DIR, frame)
    extra = {
        "ipad13": ("ipad", Frame(tpl("template-ipad13.png"), (2064, 2752), keep_aspect=True, title_base=170)),
        "duo-closed": ("duo-outer", Frame(tpl("template-duo-closed.png"), (1398, 2034), keep_aspect=True)),
        "duo-open": ("duo-inner", Frame(tpl("template-duo-open.png"), (2007, 2853), keep_aspect=True)),
    }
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
        for name, (folder, frame) in extra.items():
            lang = s["ui"] if os.path.isdir(os.path.join(ui_dir, folder, s["ui"])) else "en"
            if not os.path.isdir(os.path.join(ui_dir, folder, lang)):
                continue
            path = os.path.join(out_dir, code, name)
            os.makedirs(path, exist_ok=True)
            for n, scene in enumerate(SCENES, 1):
                ui = Image.open(os.path.join(ui_dir, folder, lang, f"{n}_{scene}.png")).convert("RGB")
                frame.compose(ui, s["titles"][n - 1], s["font"]).save(os.path.join(path, f"{n}.png"))
        done += 1
        print(f"✓ {code} (UI: {ui_lang})")
    print(f"{done} languages")


if __name__ == "__main__":
    main()
