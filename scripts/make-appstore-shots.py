#!/usr/bin/env python3
"""Makes captioned App Store screenshots from raw simulator screenshots.

Usage: python3 scripts/make-appstore-shots.py <raw-dir> <out-dir>

Reads the raw screenshots CI takes on a 6.9 inch iPhone for an [appstore] commit (ci-results:
latest/screenshots-6.9/), puts a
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
MUTED = (0xA9, 0xB3, 0xC1)
BORDER = (0x23, 0x2B, 0x38)

# In App Store order (phase 2, P5): file name, caption, smaller line under it.
SHOTS = [
    ("01-map", "What do your AIs remember?", "One map, from every AI you use"),
    ("02-map-claude", "See what each AI knows", "Filter the map by AI"),
    ("03-grade", "Check every fact", "Right, wrong, out of date, or never told it"),
    ("04-results-card", "Share your numbers", "Not your facts"),
    ("05-facts-chatgpt", "Know what each AI keeps", "Plain-language, dated summaries with sources"),
    ("06-request-preview", "Use your privacy rights", "Draft a request to the company, with the deadline"),
    ("07-rights", "Know your rights", "The privacy law where you live, in plain words"),
    ("08-your-data", "Your data stays on your iPhone", "No account, no servers, no analytics"),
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
    # A shot taken before the app drew is one flat color under the status bar (CI run 48427635599 published a
    # blank 01-map that way). Refuse it rather than caption it.
    app_area = shot.crop((0, shot.height // 10, shot.width, shot.height))
    if len(app_area.getcolors(4) or [0] * 5) < 4:
        raise SystemExit(f"error: {raw_path} looks blank (the app hadn't drawn yet); retake it")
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
    for name, caption, sub in SHOTS:
        path = os.path.join(raw, f"{name}.png")
        if not os.path.exists(path):
            print(f"missing {path}, skipped")
            continue
        image = compose(path, caption, sub)
        assert image.size == SIZE and image.mode == "RGB"
        image.save(os.path.join(out, f"{name}.png"), optimize=True)
        made += 1
    print(f"made {made} App Store screenshots in {out}")


if __name__ == "__main__":
    main()
