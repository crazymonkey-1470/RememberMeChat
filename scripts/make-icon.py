#!/usr/bin/env python3
"""Generates the 1024x1024 app icon: ground background, two wavy rings in the web color
and the You dot in the center. No text, no logos, no transparency. Needs Pillow."""
import math, os, sys
from PIL import Image, ImageDraw

SIZE = 1024
SS = 4  # supersampling for smooth lines
GROUND = (0x0D, 0x11, 0x17)
WEB = (0xA9, 0xB8, 0xCC)
HEADING = (0xF2, 0xF5, 0xF9)

def blend(c, a):
    return tuple(round(g + (w - g) * a) for g, w in zip(GROUND, c))

def main(out):
    s = SIZE * SS
    img = Image.new("RGB", (s, s), GROUND)
    d = ImageDraw.Draw(img)
    cx = cy = s / 2
    for radius, amp, phase, alpha, width in [(0.30, 0.012, 0.0, 0.5, 0.012), (0.42, 0.012, 1.2, 0.35, 0.010)]:
        pts = []
        for k in range(721):
            t = 2 * math.pi * k / 720
            r = (radius + amp * math.sin(12 * t + phase)) * s
            pts.append((cx + r * math.cos(t), cy + r * math.sin(t)))
        d.line(pts, fill=blend(WEB, alpha), width=round(width * s), joint="curve")
    dot = 0.22 * s / 2
    d.ellipse((cx - dot, cy - dot, cx + dot, cy + dot), fill=HEADING)
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.save(out, "PNG")
    print("Wrote", out)

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
