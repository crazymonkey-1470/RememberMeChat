#!/usr/bin/env python3
"""Makes captioned App Store screenshots from raw simulator screenshots.

Usage: python3 scripts/make-appstore-shots.py <raw-dir> <out-dir>

Reads the raw screenshots CI takes on a 6.9 inch iPhone (ci-results: latest/appstore/), puts a
caption above each one on the app's ground color, and writes 1320x2868 PNGs (App Store Connect's
6.9 inch size) with no transparency. Needs Pillow. Uses the app's own fonts (OFL).
Captions follow the brief's copy rules: no claim that the app deletes a company's data or shows
everything a company holds, and product names in plain text only.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FONTS = os.path.join(ROOT, "App", "Resources", "Fonts")
SIZE = (1320, 2868)
GROUND = (0x0D, 0x11, 0x17)
HEADING = (0xF2, 0xF5, 0xF9)
MUTED = (0x9A, 0xA4, 0xB2)
BORDER = (0x23, 0x2B, 0x38)

# In App Store order: file name, caption, smaller line under it.
SHOTS = [
    ("02-map", "What do your AIs remember?", "One map, from every AI you use"),
    ("06-grade", "Check every fact", "Swipe: that's me, or not me"),
    ("07-card", "See which AI knows you best", "Share your results card"),
    ("10-forget", "Ask an AI to forget", "A ready-to-paste request and a cleanup checklist"),
    ("13-request-compose", "Use your privacy rights", "Draft a request to the company, with deadlines for where you live"),
    ("12-facts-chatgpt", "Know what each AI keeps", "Plain-language, dated summaries with sources"),
    ("16-report-card", "Share your transparency report", "What you asked for, and how each company answered"),
    ("09-data", "Your data stays on your iPhone", "No account, no servers, no analytics"),
]


def font(name, size):
    try:
        return ImageFont.truetype(os.path.join(FONTS, name), size)
    except OSError:
        return ImageFont.load_default(size)


def wrap(draw, text, fnt, width):
    lines, line = [], ""
    for word in text.split():
        trial = f"{line} {word}".strip()
        if draw.textlength(trial, font=fnt) <= width or not line:
            line = trial
        else:
            lines.append(line)
            line = word
    if line:
        lines.append(line)
    return lines


def compose(raw_path, caption, sub):
    canvas = Image.new("RGB", SIZE, GROUND)
    draw = ImageDraw.Draw(canvas)
    margin = 110
    title_font = font("SpaceGrotesk-Medium.ttf", 104)
    sub_font = font("Inter-Regular.ttf", 50)
    y = 190
    title_lines = wrap(draw, caption, title_font, SIZE[0] - 2 * margin)
    sub_lines = wrap(draw, sub, sub_font, SIZE[0] - 2 * margin)
    assert len(title_lines) <= 2 and len(sub_lines) <= 2, f"caption too long: {caption!r} / {sub!r}"
    for line in title_lines:
        w = draw.textlength(line, font=title_font)
        draw.text(((SIZE[0] - w) / 2, y), line, font=title_font, fill=HEADING)
        y += 124
    y += 18
    for line in sub_lines:
        w = draw.textlength(line, font=sub_font)
        draw.text(((SIZE[0] - w) / 2, y), line, font=sub_font, fill=MUTED)
        y += 66
    top = 190 + 2 * 124 + 18 + 2 * 66 + 60  # the same for every slide, whatever the caption's length

    shot = Image.open(raw_path).convert("RGB")
    height = SIZE[1] - top - 120
    width = round(shot.width * height / shot.height)
    shot = shot.resize((width, height), Image.LANCZOS)
    left = (SIZE[0] - width) // 2
    radius = round(width * 0.11)
    mask = Image.new("L", (width, height), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, width - 1, height - 1), radius=radius, fill=255)
    draw.rounded_rectangle((left - 6, top - 6, left + width + 5, top + height + 5), radius=radius + 6, fill=BORDER)
    canvas.paste(shot, (left, top), mask)
    return canvas


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    raw, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    made = 0
    for i, (name, caption, sub) in enumerate(SHOTS, 1):
        path = os.path.join(raw, f"{name}.png")
        if not os.path.exists(path):
            print(f"missing {path}, skipped")
            continue
        image = compose(path, caption, sub)
        assert image.size == SIZE and image.mode == "RGB"
        image.save(os.path.join(out, f"{i:02d}-{name}.png"), optimize=True)
        made += 1
    print(f"made {made} App Store screenshots in {out}")


if __name__ == "__main__":
    main()
