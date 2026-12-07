#!/usr/bin/env python3
"""Draws the brand images of TV Remote: the app icon and the screenshot templates.

Palette: violet #8B5CF6 + orange #FF8A3D on deep violet #2A0F5C.
The templates have a pure green screen area that compose_screenshots.py
replaces with the app screenshot, and a dark phone frame whose top edge is
PHONE_EDGE pixels (in template pixels) above the green area.

Usage: brand_assets.py   (writes into the repository)
"""
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
DEEP, VIOLET, ORANGE = (0x2A, 0x0F, 0x5C), (0x8B, 0x5C, 0xF6), (0xFF, 0x8A, 0x3D)
WHITE = (255, 255, 255)
GREEN = (0, 255, 0)


def lerp(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def gradient(w, h, stops, angle=(1, 1)):
    """Linear gradient along (x*ax + y*ay); stops = [(pos, colour), ...]."""
    small = Image.new("RGB", (256, max(2, round(256 * h / w))))
    sw, sh = small.size
    px = small.load()
    ax, ay = angle
    span = ax * (sw - 1) + ay * (sh - 1)
    for y in range(sh):
        for x in range(sw):
            t = (ax * x + ay * y) / span
            for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
                if t <= p1:
                    px[x, y] = lerp(c0, c1, (t - p0) / (p1 - p0))
                    break
    return small.resize((w, h), Image.BICUBIC)


def soft(img, box, colour, alpha, blur, shape="ellipse"):
    mask = Image.new("L", img.size, 0)
    d = ImageDraw.Draw(mask)
    getattr(d, shape)(box, fill=alpha)
    mask = mask.filter(ImageFilter.GaussianBlur(blur))
    return Image.composite(Image.new("RGB", img.size, colour), img, mask)


def icon(path):
    S, k = 4096, 4
    img = gradient(S, S, [(0, DEEP), (0.42, VIOLET), (1, ORANGE)])
    img = soft(img, (-S * 0.2, -S * 0.5, S * 0.9, S * 0.45), WHITE, 70, S * 0.08)
    x0, y0, x1, y1 = 180 * k, 320 * k, 780 * k, 740 * k
    img = soft(img, (x0, y0 + 30 * k, x1, y1 + 30 * k), (40, 10, 60), 90, 40 * k, "rectangle")
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x0, y0, x1, y1), radius=70 * k, outline=WHITE, width=52 * k)
    d.rounded_rectangle((360 * k, 790 * k, 600 * k, 832 * k), radius=21 * k, fill=WHITE)
    cx, cy, r = 480 * k, 530 * k, 105 * k
    d.polygon([(cx - r * 0.75, cy - r), (cx - r * 0.75, cy + r), (cx + r * 1.05, cy)], fill=WHITE)
    bx, by = 812 * k, 288 * k
    for rad in (70, 125):
        d.arc((bx - rad * k, by - rad * k, bx + rad * k, by + rad * k), start=-90, end=0, fill=WHITE, width=34 * k)
    d.ellipse((bx - 22 * k, by - 22 * k, bx + 22 * k, by + 22 * k), fill=WHITE)
    img.resize((1024, 1024), Image.LANCZOS).convert("RGB").save(path)  # no alpha channel


def template(path, size, screen, radius, bezel, island):
    W, H = size
    x0, y0, x1, y1 = screen
    img = gradient(W, H, [(0, DEEP), (0.55, VIOLET), (1, ORANGE)], angle=(0.6, 1))
    # Large soft highlights give depth without competing with the headline.
    img = soft(img, (-W * 0.4, H * 0.35, W * 0.6, H * 0.8), (0xB9, 0x8C, 0xFF), 60, W * 0.12)
    img = soft(img, (W * 0.5, H * 0.6, W * 1.4, H * 1.1), ORANGE, 110, W * 0.12)
    # Phone: shadow, light rim, dark bezel, green screen, camera island.
    fx0, fy0, fx1, fy1 = x0 - bezel, y0 - bezel, x1 + bezel, y1 + bezel
    img = soft(img, (fx0 + 10, fy0 + 40, fx1 - 10, fy1 + 60), (20, 6, 40), 150, W * 0.03, "rectangle")
    d = ImageDraw.Draw(img)
    rim = max(3, bezel // 7)
    d.rounded_rectangle((fx0 - rim, fy0 - rim, fx1 + rim, fy1 + rim), radius=radius + bezel + rim, fill=(0xD9, 0xCC, 0xF5))
    d.rounded_rectangle((fx0, fy0, fx1, fy1), radius=radius + bezel, fill=(0x14, 0x10, 0x1C))
    d.rounded_rectangle((x0, y0, x1, y1), radius=radius, fill=GREEN)
    if island:
        iw, ih = island
        cx = (x0 + x1) / 2
        d.rounded_rectangle((cx - iw / 2, y0 + ih * 0.45, cx + iw / 2, y0 + ih * 1.45), radius=ih / 2, fill=(0, 0, 0))
    img.save(path)


def main():
    icon(os.path.join(ROOT, "TVRemote", "Assets.xcassets", "AppIcon.appiconset", "AppIcon.png"))
    shots = os.path.join(ROOT, "appstore", "screenshots")
    template(os.path.join(shots, "template.png"), (1320, 2868), (205, 640, 1115, 2560),
             radius=118, bezel=26, island=(250, 72))
    template(os.path.join(shots, "template-ipad13.png"), (2064, 2752), (412, 860, 1652, 2540),
             radius=46, bezel=40, island=None)
    print("icon and templates written")


if __name__ == "__main__":
    main()
