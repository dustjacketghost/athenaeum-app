"""Draws the app with the icons Hads chose, at build time.

The app's code names its icons three ways: Flutter's Material icons (`Icons.x`),
Lucide (`LucideIcons.x`) and the Athenaeum's own font (`SiteIcons.x`). Each is a
glyph in an icon font. This replaces the drawing of every glyph listed in
scripts/stacks/icons/choices.json with the chosen icon's outline
(scripts/stacks/icons/outlines.json, made by make_icon_outlines.py), inside the
three font files the build packs into the app:

- Material: <Flutter SDK>/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf
- Lucide:   the lucide_icons_flutter package's assets/lucide.ttf
- Site:     assets/fonts/athenaeum_icons.ttf

No Dart file changes, so Absorb's updates keep merging cleanly, and an icon
that has no choice yet stays as it is. Each new drawing sits in the middle of
the glyph's box at its natural size, like the Material icon the screens were
laid out for.

The build workflow runs this just before it builds the app, after the tests,
which measure the fonts as they come. The Material and Lucide fonts live
outside the repo, in the build tools, so the first run keeps an untouched copy
beside each, every run starts from that copy, and `--restore` puts the copies
back (the workflow does that after the build, so a cached Flutter is never
left redrawn). Undo the third with `git checkout -- assets/fonts`.

Run from the repo root, after `flutter pub get`:
  python3 scripts/stacks/swap_icons.py            (needs: pip install fonttools)
  python3 scripts/stacks/swap_icons.py --restore
"""

import json
import logging
import os
import re
import shutil
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse

ICONS = Path("scripts/stacks/icons")
# The fonts carry a few harmless oddities that fontTools would otherwise warn about on every build.
logging.getLogger("fontTools").setLevel(logging.ERROR)
STEP = re.compile(r"([MLQCZ])([^MLQCZ]*)")
DRAW = {"M": "moveTo", "L": "lineTo", "Q": "qCurveTo", "C": "curveTo", "Z": "closePath"}


def flutter_root():
    root = os.environ.get("FLUTTER_ROOT")
    if not root:
        flutter = shutil.which("flutter")
        if not flutter:
            sys.exit("swap_icons: cannot find Flutter (set FLUTTER_ROOT)")
        root = Path(flutter).resolve().parent.parent
    return Path(root)


def lucide_package():
    config = Path(".dart_tool/package_config.json")
    if not config.exists():
        sys.exit("swap_icons: run `flutter pub get` first")
    for package in json.loads(config.read_text())["packages"]:
        if package["name"] == "lucide_icons_flutter":
            uri = package["rootUri"]
            if uri.startswith("file:"):
                return Path(unquote(urlparse(uri).path))
            return (config.parent / uri).resolve()
    sys.exit("swap_icons: the lucide_icons_flutter package is not installed")


def code_points(dart_file, pattern):
    return {name: int(code, 0) for name, code in re.findall(pattern, Path(dart_file).read_text(encoding="utf-8"))}


def fonts():
    """Each icon font: (file, code point of every icon name, keep an untouched copy)."""
    flutter = flutter_root()
    lucide = lucide_package()
    return {
        "material": (
            flutter / "bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf",
            code_points(
                flutter / "packages/flutter/lib/src/material/icons.dart",
                r"static const IconData (\w+) =\s*IconData\(\s*(0x[0-9a-f]+)",
            ),
            True,
        ),
        "lucide": (
            lucide / "assets/lucide.ttf",
            code_points(lucide / "lib/lucide_icons.dart", r"static const IconData (\w+) =\s*(?:const )?IconData\((\d+)"),
            True,
        ),
        "site": (
            Path("assets/fonts/athenaeum_icons.ttf"),
            code_points("lib/stacks/site_icons.dart", r"static const IconData (\w+) = IconData\((0x[0-9a-f]+)"),
            False,
        ),
    }


def draw(outline, pen):
    for letter, numbers in STEP.findall(outline):
        values = [float(n) for n in numbers.split()]
        getattr(pen, DRAW[letter])(*zip(values[0::2], values[1::2]))


def original_of(font_file):
    return font_file.with_name(font_file.name + ".athenaeum-original")


def swap(font_file, codes, chosen, outlines, keep_original):
    """Replaces the chosen glyphs in one font file. Returns what could not be done."""
    from fontTools.misc.transform import Transform
    from fontTools.pens.cu2quPen import Cu2QuPen
    from fontTools.pens.t2CharStringPen import T2CharStringPen
    from fontTools.pens.transformPen import TransformPen
    from fontTools.pens.ttGlyphPen import TTGlyphPen
    from fontTools.ttLib import TTFont

    problems = []
    original = original_of(font_file)
    if keep_original and not original.exists():
        shutil.copyfile(font_file, original)
    font = TTFont(original if keep_original else font_file)
    em = font["head"].unitsPerEm
    middle = (font["hhea"].ascent + font["hhea"].descent) / 2
    scale = em / 24
    # The outlines are on a 24 box with y pointing down; a font's y points up.
    place = Transform(scale, 0, 0, -scale, em / 2 - 12 * scale, middle + 12 * scale)
    cmap = font.getBestCmap()
    top = font["CFF "].cff.topDictIndex[0] if "CFF " in font else None
    for name, choice in chosen.items():
        glyph = cmap.get(codes.get(name, -1))
        if choice not in outlines:
            problems.append(f"{name}: no outline for {choice} (run make_icon_outlines.py)")
        elif glyph is None:
            problems.append(f"{name}: not an icon in {font_file.name}")
        elif top is not None:
            advance = font["hmtx"][glyph][0]
            private = top.Private
            width = None if advance == private.defaultWidthX else advance - private.nominalWidthX
            pen = T2CharStringPen(width, None)
            draw(outlines[choice], TransformPen(pen, place))
            top.CharStrings[glyph] = pen.getCharString(private=private, globalSubrs=top.GlobalSubrs)
        else:
            pen = TTGlyphPen(None)
            draw(outlines[choice], TransformPen(Cu2QuPen(pen, em / 2000, reverse_direction=False), place))
            drawn = pen.glyph()
            font["glyf"][glyph] = drawn
            drawn.recalcBounds(font["glyf"])
            font["hmtx"][glyph] = (font["hmtx"][glyph][0], drawn.xMin if drawn.numberOfContours else 0)
    if not problems:
        font.save(font_file)
    return problems


def restore():
    try:
        found = fonts()
    except SystemExit as reason:
        print(f"swap_icons: nothing to put back ({reason})")
        return
    for font_file, _, keep_original in found.values():
        if keep_original and original_of(font_file).exists():
            original_of(font_file).replace(font_file)
            print(f"swap_icons: put back {font_file}")


def main():
    if sys.argv[1:] == ["--restore"]:
        return restore()
    choices = json.loads((ICONS / "choices.json").read_text())
    outlines = json.loads((ICONS / "outlines.json").read_text())
    problems = []
    for family, (font_file, codes, keep_original) in fonts().items():
        if not font_file.exists():
            problems.append(f"{font_file} is missing")
            continue
        found = swap(font_file, codes, choices[family], outlines, keep_original)
        problems += found
        if not found:
            print(f"swap_icons: {len(choices[family])} {family} icons redrawn in {font_file}")
    if problems:
        sys.exit("swap_icons: the icons could not be swapped:\n" + "\n".join(problems))


if __name__ == "__main__":
    main()
