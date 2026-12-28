"""Draws the app icon (stumps inside a C) for Android, iOS and Windows.

Run: python3 tool/make_icon.py   (needs Pillow)
"""

import json
import math
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
GREEN, LIME = (11, 31, 23), (183, 243, 74)
ARC_START, ARC_SWEEP = 0.7, 4.9  # radians, as CpSymbol draws it


def icon(size, fill=0.66):
    """The mark on a 24-unit grid, taking `fill` of the width."""
    big = size * 4
    image = Image.new("RGB", (big, big), GREEN)
    draw = ImageDraw.Draw(image)
    scale = big * fill / 22.6
    at = lambda x, y: (big / 2 + (x - 12) * scale, big / 2 + (y - 12) * scale)

    def line(a, b, width):
        draw.line([at(*a), at(*b)], fill=LIME, width=round(width * scale))
        for p in (a, b):
            dot(p, width)

    def dot(p, width):
        x, y = at(*p)
        r = width * scale / 2
        draw.ellipse([x - r, y - r, x + r, y + r], fill=LIME)

    for i in range(241):
        a = ARC_START + ARC_SWEEP * i / 240
        dot((12 + 10 * math.cos(a), 12 + 10 * math.sin(a)), 2.6)
    for x in (9.0, 12.4, 15.8):
        line((x, 8.8), (x, 16.5), 2.0)
    line((8.8, 6.8), (16.0, 6.8), 1.4)
    return image.resize((size, size), Image.LANCZOS)


res = ROOT / "android/app/src/main/res"
for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    icon(size).save(res / f"mipmap-{density}/ic_launcher.png")

ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for entry in json.loads((ios / "Contents.json").read_text())["images"]:
    points = float(entry["size"].split("x")[0])
    pixels = round(points * int(entry["scale"].rstrip("x")))
    icon(pixels).save(ios / entry["filename"])

sizes = [256, 128, 64, 48, 32, 16]
icon(256).save(ROOT / "windows/runner/resources/app_icon.ico", sizes=[(n, n) for n in sizes])
