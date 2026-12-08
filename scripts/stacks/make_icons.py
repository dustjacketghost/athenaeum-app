"""Draws the Athenaeum launcher and splash icons into the stacks flavor.

Run from the repo root: python3 scripts/stacks/make_icons.py
Needs Pillow. The artwork is the gold library seal in
scripts/stacks/athenaeum_seal.svg, rendered once to athenaeum_seal_1024.png
(transparent, 1024 px, the SVG embeds Cinzel so any browser draws it the same)
so this script only needs Pillow. The color list mirrors
lib/utils/app_icon_palette.dart so every icon color in Settings still has a
matching launcher entry; the seal stays the same and only the background
changes. Classic is a deep red that darkens toward the edges, drawn by
res/drawable/ic_launcher_classic_background.xml on adaptive launchers.
"""

from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).parent
SEAL = Image.open(HERE / "athenaeum_seal_1024.png").convert("RGBA")
RES = Path("android/app/src/stacks/res")
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

CLASSIC = 0xFF5A1420
CLASSIC_CENTER = (0x7A, 0x1C, 0x2A)
CLASSIC_EDGE = (0x2E, 0x08, 0x10)
VARIANTS = {
    "light": 0xFFF7F7F5,
    "teal": 0xFF1F7A72,
    "blue": 0xFF2F5FB3,
    "sky": 0xFF9FD0EE,
    "purple": 0xFF6A4CAF,
    "pink": 0xFFF2A7BB,
    "red": 0xFFC8432B,
    "orange": 0xFFE8833A,
    "yellow": 0xFFF2C94C,
    "green": 0xFF2E7D5B,
}


def rgba(argb):
    return ((argb >> 16) & 255, (argb >> 8) & 255, argb & 255, (argb >> 24) & 255)


def vignette():
    small = Image.new("RGBA", (256, 256))
    px = small.load()
    for y in range(256):
        for x in range(256):
            t = min(1.0, ((x - 128) ** 2 + (y - 108) ** 2) ** 0.5 / 192)
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(CLASSIC_CENTER, CLASSIC_EDGE)) + (255,)
    return small.resize((1024, 1024), Image.BICUBIC)


def seal(size, background=None, scale=1.0):
    if background == CLASSIC:
        canvas = vignette()
    else:
        canvas = Image.new("RGBA", (1024, 1024), rgba(background) if background else (0, 0, 0, 0))
    art = SEAL if scale == 1.0 else SEAL.resize((round(1024 * scale),) * 2, Image.LANCZOS)
    offset = (1024 - art.width) // 2
    canvas.alpha_composite(art, (offset, offset))
    return canvas.resize((size, size), Image.LANCZOS)


def save(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


def main():
    options = {"": CLASSIC, **{f"_{k}": v for k, v in VARIANTS.items()}}
    for density, factor in DENSITIES.items():
        fg_size = round(108 * factor)
        legacy_size = round(48 * factor)
        splash_size = round(96 * factor)
        fg = seal(fg_size)
        for suffix, bg in options.items():
            save(fg, RES / f"drawable-{density}/ic_launcher{suffix}_foreground.png")
            legacy = seal(legacy_size, background=bg)
            mask = Image.new("L", legacy.size, 0)
            ImageDraw.Draw(mask).rounded_rectangle(
                [0, 0, legacy_size - 1, legacy_size - 1], radius=legacy_size * 0.22, fill=255
            )
            legacy.putalpha(mask)
            save(legacy, RES / f"mipmap-{density}/ic_launcher{suffix}.png")
        splash = seal(splash_size, scale=0.8)
        save(splash, RES / f"drawable-{density}/splash.png")
        save(splash, RES / f"drawable-{density}/android12splash.png")
        save(splash, RES / f"drawable-night-{density}/android12splash.png")
    values = RES / "values/colors.xml"
    values.parent.mkdir(parents=True, exist_ok=True)
    values.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        f'    <color name="ic_launcher_background">#{CLASSIC & 0xFFFFFF:06X}</color>\n'
        "</resources>\n"
    )


if __name__ == "__main__":
    main()
