"""Draws the Athenaeum launcher and splash icons into the stacks flavor.

Run from the repo root: python3 scripts/stacks/make_icons.py
Needs Pillow. The owl artwork is scripts/stacks/athenaeum_owl.svg, rendered once
to athenaeum_owl_1024.png (transparent, 1024 px) so this script only needs Pillow.
The color list mirrors lib/utils/app_icon_palette.dart so every icon color in
Settings still has a matching launcher entry; the owl stays the same and only
the background changes.
"""

from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).parent
OWL = Image.open(HERE / "athenaeum_owl_1024.png").convert("RGBA")
RES = Path("android/app/src/stacks/res")
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

CLASSIC = 0xFF172440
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


def owl(size, background=None, scale=1.0):
    canvas = Image.new("RGBA", (1024, 1024), rgba(background) if background else (0, 0, 0, 0))
    art = OWL if scale == 1.0 else OWL.resize((round(1024 * scale),) * 2, Image.LANCZOS)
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
        fg = owl(fg_size)
        for suffix, bg in options.items():
            save(fg, RES / f"drawable-{density}/ic_launcher{suffix}_foreground.png")
            legacy = owl(legacy_size, background=bg)
            mask = Image.new("L", legacy.size, 0)
            ImageDraw.Draw(mask).rounded_rectangle(
                [0, 0, legacy_size - 1, legacy_size - 1], radius=legacy_size * 0.22, fill=255
            )
            legacy.putalpha(mask)
            save(legacy, RES / f"mipmap-{density}/ic_launcher{suffix}.png")
        splash = owl(splash_size, scale=0.8)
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
