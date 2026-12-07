"""Draws the Dawson's Stacks launcher and splash icons into the stacks flavor.

Run from the repo root: python3 scripts/stacks/make_icons.py
Needs Pillow. The color list mirrors lib/utils/app_icon_palette.dart so every
icon color in Settings still has a matching launcher entry.
"""

from pathlib import Path

from PIL import Image, ImageDraw

RES = Path("android/app/src/stacks/res")
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

CLASSIC = (0xFF1E2A3A, 0xFFF2E6D0)
VARIANTS = {
    "light": (0xFFF7F7F5, 0xFF2A9D90),
    "teal": (0xFF1F7A72, 0xFFFFFFFF),
    "blue": (0xFF2F5FB3, 0xFFFFFFFF),
    "sky": (0xFF9FD0EE, 0xFF0F2A3D),
    "purple": (0xFF6A4CAF, 0xFFFFFFFF),
    "pink": (0xFFF2A7BB, 0xFF3D0F1F),
    "red": (0xFFC8432B, 0xFFFFFFFF),
    "orange": (0xFFE8833A, 0xFFFFFFFF),
    "yellow": (0xFFF2C94C, 0xFF2B2410),
    "green": (0xFF2E7D5B, 0xFFFFFFFF),
}

# Three books lying flat, each as (left, top, right, bottom) on a 1024 canvas.
BOOKS = [
    (236, 610, 788, 742),
    (300, 450, 736, 582),
    (262, 290, 762, 422),
]
SPINE_INSET = 34
RADIUS = 26


def rgba(argb):
    return ((argb >> 16) & 255, (argb >> 8) & 255, argb & 255, (argb >> 24) & 255)


def draw_books(size, ink, cutout, background=None, scale=1.0):
    big = 1024
    img = Image.new("RGBA", (big, big), rgba(background) if background else (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = big / 2
    for left, top, right, bottom in BOOKS:
        box = [c + (v - c) * scale for v in (left, top, right, bottom)]
        d.rounded_rectangle(box, radius=RADIUS * scale, fill=rgba(ink))
        spine_x = box[0] + SPINE_INSET * scale
        d.rectangle(
            [spine_x, box[1] + 22 * scale, spine_x + 14 * scale, box[3] - 22 * scale],
            fill=rgba(cutout) if background is not None or cutout else (0, 0, 0, 0),
        )
        page_y = box[1] + (box[3] - box[1]) / 2
        d.rectangle(
            [box[2] - 150 * scale, page_y - 6 * scale, box[2] - 40 * scale, page_y + 6 * scale],
            fill=rgba(cutout) if background is not None or cutout else (0, 0, 0, 0),
        )
    return img.resize((size, size), Image.LANCZOS)


def save(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


def main():
    options = {"": CLASSIC, **{f"_{k}": v for k, v in VARIANTS.items()}}
    for density, factor in DENSITIES.items():
        fg_size = round(108 * factor)
        legacy_size = round(48 * factor)
        splash_size = round(96 * factor)
        for suffix, (bg, ink) in options.items():
            fg = draw_books(fg_size, ink, bg, scale=1.0)
            save(fg, RES / f"drawable-{density}/ic_launcher{suffix}_foreground.png")
            legacy = draw_books(legacy_size, ink, bg, background=bg, scale=0.82)
            mask = Image.new("L", legacy.size, 0)
            ImageDraw.Draw(mask).rounded_rectangle(
                [0, 0, legacy_size - 1, legacy_size - 1], radius=legacy_size * 0.22, fill=255
            )
            legacy.putalpha(mask)
            save(legacy, RES / f"mipmap-{density}/ic_launcher{suffix}.png")
        splash = draw_books(splash_size, CLASSIC[1], 0xFF000000, scale=0.95)
        save(splash, RES / f"drawable-{density}/splash.png")
        save(splash, RES / f"drawable-{density}/android12splash.png")
        save(splash, RES / f"drawable-night-{density}/android12splash.png")
    values = RES / "values/colors.xml"
    values.parent.mkdir(parents=True, exist_ok=True)
    bg = CLASSIC[0]
    values.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        f'    <color name="ic_launcher_background">#{bg & 0xFFFFFF:06X}</color>\n'
        "</resources>\n"
    )


if __name__ == "__main__":
    main()
