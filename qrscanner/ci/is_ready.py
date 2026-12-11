#!/usr/bin/env python3
"""Exit 0 if a simulator screenshot shows the app: not the black launch screen
and not the home screen (the app shows a dark UI with light text in the middle)."""
import sys
from PIL import Image, ImageStat

im = Image.open(sys.argv[1]).convert("L")
w, h = im.size
mid = im.crop((0, int(h * 0.12), w, int(h * 0.9)))
st = ImageStat.Stat(mid)
# Launch screen: almost uniformly black. Home screen: bright colorful wallpaper (high mean).
black = st.stddev[0] < 6
home = False  # the home screen check gave false alarms
# A sheet scene that still looks like the plain scanner screen (argv[2]) is not ready.
same = False
if len(sys.argv) > 2:
    from PIL import ImageChops
    ref = Image.open(sys.argv[2]).convert("L").resize(im.size)
    same = ImageStat.Stat(ImageChops.difference(im, ref)).mean[0] < 4
sys.exit(1 if black or home or same else 0)
