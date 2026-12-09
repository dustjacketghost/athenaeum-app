"""Draws the Athenaeum launcher and splash icons into the stacks flavor.

Run from the repo root: python3 scripts/stacks/make_icons.py
Needs Pillow.

The icons are finished 1024 px paintings in scripts/stacks/icon_art/ (a
temple over an open book). Their corners are transparent, so the script fills
them in, then splits each into a blurred background layer and a sharp middle
that fades out at its edges, so any launcher shape shows the whole temple and
book. PICTURES must match stacksIconArt in lib/stacks/app_icons.dart, which
draws the previews in Settings. "classic" (Twilight purple) is the default.

Absorb's other launcher entries in HIDDEN still exist, so they get the
default painting too: a phone left on one of them shows the default icon.

The splash screen is still the gold library seal in
scripts/stacks/athenaeum_seal.svg, rendered once to athenaeum_seal_1024.png
(transparent, 1024 px; the SVG embeds Cinzel so any browser draws it the same).
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).parent
ART = HERE / "icon_art"
SEAL = Image.open(HERE / "athenaeum_seal_1024.png").convert("RGBA")
RES = Path("android/app/src/stacks/res")
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

# id: file in icon_art/ (without .png)
PICTURES = {
    "classic": "twilight_purple",
    "light": "celestial_indigo",
    "purple": "amethyst_and_rose",
    "sky": "midnight_teal",
    "yellow": "royal_cobalt_and_blue",
    "orange": "cosmic_plum_and_magenta",
}
HIDDEN = ["red", "green", "teal", "blue", "pink"]

# How wide a painting's sharp middle is in the 108 dp adaptive layer. Launchers
# show the middle 72 dp; at 68 a round mask still keeps the book's corners.
PICTURE_DP = 68


def save(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


def suffix(id):
    return "" if id == "classic" else f"_{id}"


def write_xml(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + text)


def filled(art):
    """The painting with its transparent corners filled from nearby colors."""
    small = art.resize((128, 128), Image.LANCZOS)
    for _ in range(6):
        under = small.filter(ImageFilter.GaussianBlur(4))
        under.putalpha(255)
        under.alpha_composite(small)
        small = under
    out = small.resize(art.size, Image.BICUBIC)
    out.alpha_composite(art)
    return out


def stretched(middle, layer):
    """[middle] centered on a [layer] px square, its edge pixels stretched out to fill it."""
    size = middle.width
    pad = (layer - size) // 2
    out = Image.new("RGBA", (layer, layer))
    for box, strip in [
        ((0, 0, 1, 1), (pad, pad)),
        ((size - 1, 0, size, 1), (pad, pad)),
        ((0, size - 1, 1, size), (pad, pad)),
        ((size - 1, size - 1, size, size), (pad, pad)),
    ]:
        x = 0 if box[0] == 0 else pad + size
        y = 0 if box[1] == 0 else pad + size
        out.paste(middle.crop(box).resize((layer - x if x else pad, layer - y if y else pad)), (x, y))
    out.paste(middle.crop((0, 0, size, 1)).resize((size, pad)), (pad, 0))
    out.paste(middle.crop((0, size - 1, size, size)).resize((size, layer - pad - size)), (pad, pad + size))
    out.paste(middle.crop((0, 0, 1, size)).resize((pad, size)), (0, pad))
    out.paste(middle.crop((size - 1, 0, size, size)).resize((layer - pad - size, size)), (pad + size, pad))
    out.paste(middle, (pad, pad))
    return out


def layers(full, layer):
    """The blurred background and the faded-edge foreground, each [layer] px."""
    size = round(layer * PICTURE_DP / 108)
    middle = full.resize((size, size), Image.LANCZOS)
    bg = stretched(middle, layer).filter(ImageFilter.GaussianBlur(layer * 0.03))
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=size * 0.18, fill=255)
    middle.putalpha(mask.filter(ImageFilter.GaussianBlur(size * 0.025)))
    fg = Image.new("RGBA", (layer, layer), (0, 0, 0, 0))
    fg.alpha_composite(middle, ((layer - size) // 2,) * 2)
    return bg, fg


def edge_color(full):
    """The average color of the painting's outer rim, as RRGGBB."""
    small = full.resize((64, 64), Image.LANCZOS).convert("RGB")
    rim = [small.getpixel((x, y)) for x in range(64) for y in range(64) if min(x, y, 63 - x, 63 - y) < 4]
    return "".join(f"{round(sum(c[i] for c in rim) / len(rim)):02X}" for i in range(3))


def write_launcher(id, art, full):
    for density, factor in DENSITIES.items():
        bg, fg = layers(full, round(108 * factor))
        save(bg, RES / f"drawable-{density}/ic_launcher_{id}_background.png")
        save(fg, RES / f"drawable-{density}/ic_launcher{suffix(id)}_foreground.png")
        legacy = art.resize((round(48 * factor),) * 2, Image.LANCZOS)
        save(legacy, RES / f"mipmap-{density}/ic_launcher{suffix(id)}.png")
    (RES / f"drawable/ic_launcher_{id}_background.xml").unlink(missing_ok=True)
    write_xml(
        RES / f"mipmap-anydpi-v26/ic_launcher{suffix(id)}.xml",
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        f'  <background android:drawable="@drawable/ic_launcher_{id}_background"/>\n'
        f'  <foreground android:drawable="@drawable/ic_launcher{suffix(id)}_foreground"/>\n'
        "</adaptive-icon>\n",
    )


def write_splash():
    for density, factor in DENSITIES.items():
        size = round(96 * factor)
        art = SEAL.resize((round(1024 * 0.8),) * 2, Image.LANCZOS)
        canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
        canvas.alpha_composite(art, ((1024 - art.width) // 2,) * 2)
        splash = canvas.resize((size, size), Image.LANCZOS)
        save(splash, RES / f"drawable-{density}/splash.png")
        save(splash, RES / f"drawable-{density}/android12splash.png")
        save(splash, RES / f"drawable-night-{density}/android12splash.png")


def main():
    for id, name in PICTURES.items():
        art = Image.open(ART / f"{name}.png").convert("RGBA")
        full = filled(art)
        write_launcher(id, art, full)
        save(full.resize((192, 192), Image.LANCZOS), Path(f"assets/icon/athenaeum_{name}.png"))
        if id == "classic":
            default = (art, full)
            write_xml(
                RES / "values/colors.xml",
                f'<resources>\n    <color name="ic_launcher_background">#{edge_color(full)}</color>\n</resources>\n',
            )
    for id in HIDDEN:
        write_launcher(id, *default)
    write_splash()


if __name__ == "__main__":
    main()
