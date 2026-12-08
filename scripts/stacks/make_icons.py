"""Draws the Athenaeum launcher and splash icons into the stacks flavor.

Run from the repo root: python3 scripts/stacks/make_icons.py
Needs Pillow. The artwork is the gold library seal in
scripts/stacks/athenaeum_seal.svg, rendered once to athenaeum_seal_1024.png
(transparent, 1024 px; the SVG embeds Cinzel so any browser draws it the same)
so this script only needs Pillow.

The Athenaeum offers the colors in PICKABLE, each a background that darkens
from the middle toward the edges. They must match stacksAppIcons in
lib/stacks/app_icons.dart, which draws the previews in Settings. Absorb's
other icon colors in OTHER still get launcher files, because their launcher
entries still exist, but Settings no longer offers them.
"""

from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).parent
SEAL = Image.open(HERE / "athenaeum_seal_1024.png").convert("RGBA")
RES = Path("android/app/src/stacks/res")
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

# id: (middle, edge)
PICKABLE = {
    "classic": (0x5E1220, 0x22060B),
    "green": (0x2A5A3E, 0x0E2618),
    "teal": (0x1F6F6A, 0x0A2E2C),
    "blue": (0x1E3355, 0x0B1426),
    "pink": (0xE0559A, 0x9A2462),
}
OTHER = {
    "light": 0xF7F7F5,
    "sky": 0x9FD0EE,
    "purple": 0x6A4CAF,
    "red": 0xC8432B,
    "orange": 0xE8833A,
    "yellow": 0xF2C94C,
}

# Matches the gradient in the XML backgrounds and in the Settings preview:
# centered a little above the middle, reaching the edge color at 75% of the width.
CENTER_Y = 0.42
RADIUS = 0.75


def rgb(value):
    return ((value >> 16) & 255, (value >> 8) & 255, value & 255)


def background(id):
    if id in OTHER:
        return Image.new("RGBA", (1024, 1024), rgb(OTHER[id]) + (255,))
    middle, edge = (rgb(c) for c in PICKABLE[id])
    small = Image.new("RGBA", (256, 256))
    px = small.load()
    for y in range(256):
        for x in range(256):
            t = min(1.0, ((x - 128) ** 2 + (y - 256 * CENTER_Y) ** 2) ** 0.5 / (256 * RADIUS))
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(middle, edge)) + (255,)
    return small.resize((1024, 1024), Image.BICUBIC)


def seal(size, id=None, scale=1.0):
    canvas = background(id) if id else Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    art = SEAL if scale == 1.0 else SEAL.resize((round(1024 * scale),) * 2, Image.LANCZOS)
    offset = (1024 - art.width) // 2
    canvas.alpha_composite(art, (offset, offset))
    return canvas.resize((size, size), Image.LANCZOS)


def save(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


def suffix(id):
    return "" if id == "classic" else f"_{id}"


def write_xml(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + text)


def write_adaptive(id):
    middle, edge = PICKABLE[id]
    write_xml(
        RES / f"drawable/ic_launcher_{id}_background.xml",
        '<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">\n'
        "    <gradient\n"
        '        android:type="radial"\n'
        '        android:centerX="0.5"\n'
        f'        android:centerY="{CENTER_Y}"\n'
        f'        android:gradientRadius="{round(RADIUS * 100)}%p"\n'
        f'        android:startColor="#{middle:06X}"\n'
        f'        android:endColor="#{edge:06X}" />\n'
        "</shape>\n",
    )
    write_xml(
        RES / f"mipmap-anydpi-v26/ic_launcher{suffix(id)}.xml",
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        f'  <background android:drawable="@drawable/ic_launcher_{id}_background"/>\n'
        "  <foreground>\n"
        "      <inset\n"
        f'          android:drawable="@drawable/ic_launcher{suffix(id)}_foreground"\n'
        '          android:inset="16%" />\n'
        "  </foreground>\n"
        "</adaptive-icon>\n",
    )


def main():
    ids = [*PICKABLE, *OTHER]
    for density, factor in DENSITIES.items():
        fg_size = round(108 * factor)
        legacy_size = round(48 * factor)
        splash_size = round(96 * factor)
        fg = seal(fg_size)
        for id in ids:
            save(fg, RES / f"drawable-{density}/ic_launcher{suffix(id)}_foreground.png")
            legacy = seal(legacy_size, id)
            mask = Image.new("L", legacy.size, 0)
            ImageDraw.Draw(mask).rounded_rectangle(
                [0, 0, legacy_size - 1, legacy_size - 1], radius=legacy_size * 0.22, fill=255
            )
            legacy.putalpha(mask)
            save(legacy, RES / f"mipmap-{density}/ic_launcher{suffix(id)}.png")
        splash = seal(splash_size, scale=0.8)
        save(splash, RES / f"drawable-{density}/splash.png")
        save(splash, RES / f"drawable-{density}/android12splash.png")
        save(splash, RES / f"drawable-night-{density}/android12splash.png")
    for id in PICKABLE:
        write_adaptive(id)
    write_xml(
        RES / "values/colors.xml",
        "<resources>\n"
        f'    <color name="ic_launcher_background">#{PICKABLE["classic"][0]:06X}</color>\n'
        "</resources>\n",
    )
    save(SEAL.resize((256, 256), Image.LANCZOS), Path("assets/icon/athenaeum_seal.png"))


if __name__ == "__main__":
    main()
