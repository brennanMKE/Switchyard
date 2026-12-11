#!/usr/bin/env python3
# round-window-corners.py <in.png> <out.png> [radius-px] -- #0738: makes a window
# screenshot's rounded corners transparent (default radius 26 px, macOS 26 at 1x),
# so the wallpaper behind them does not show on the website. Needs Pillow.
import sys
from PIL import Image, ImageDraw
src, dst = sys.argv[1], sys.argv[2]
r = int(sys.argv[3]) if len(sys.argv) > 3 else 26
im = Image.open(src).convert("RGBA")
w, h = im.size
s = 4
mask = Image.new("L", (w*s, h*s), 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, w*s-1, h*s-1), radius=r*s, fill=255)
mask = mask.resize((w, h), Image.LANCZOS)
im.putalpha(mask)
im.save(dst)
