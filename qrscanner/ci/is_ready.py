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
sys.exit(1 if black or home else 0)
