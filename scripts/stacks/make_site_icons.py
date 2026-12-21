"""Makes the Athenaeum's icon font: the website's icons at the app's sizes.

The website draws its icons with Lucide. Lucide fills more of its box than the
Material icons the app's screens were built with, so at the same `size:` a
Lucide icon is drawn about a tenth larger. This copies each Lucide icon listed
below into a small font of its own, scaled about the middle of its box so its
drawing is as large as the Material icon it stands in for: no longer on its
longer side and covering no more of the box, since the two are rarely the same
shape (the smallest one, when it stands in for several). Screens then swap
icons without changing any size or spacing.

Writes assets/fonts/athenaeum_icons.ttf and lib/stacks/site_icons.dart.
Run from the repo root after `flutter pub get`, when an icon is added:

  pip install fonttools
  python3 scripts/stacks/make_site_icons.py \\
      --flutter "$(dirname "$(dirname "$(command -v flutter)")")" \\
      --lucide ~/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.5

Lucide is used under the ISC license (https://lucide.dev/license).
"""

import argparse
import re
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.misc.transform import Transform
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

FAMILY = "AthenaeumIcons"
FONT = Path("assets/fonts/athenaeum_icons.ttf")
DART = Path("lib/stacks/site_icons.dart")
FIRST_CODEPOINT = 0xE000
# A drawing is never made larger than its box. One that would have to shrink
# below SMALLEST is a poor stand-in: the run stops and names it.
SMALLEST, LARGEST = 0.5, 1.1

# Lucide icon -> the Material icons it replaces in the app. Keep the order:
# an icon's place sets its code in the font.
ICONS = {
    "bookOpen": ["menu_book_rounded", "menu_book_outlined", "auto_stories_rounded"],
    "headphones": ["headphones_rounded"],
    "search": ["search_rounded"],
    "x": ["close_rounded"],
    "check": ["check_rounded"],
    "circleCheck": ["check_circle_rounded"],
    "circleAlert": ["error_outline_rounded"],
    "triangleAlert": ["warning_amber_rounded"],
    "chevronDown": ["expand_more_rounded"],
    "chevronLeft": ["chevron_left_rounded"],
    "chevronRight": ["chevron_right_rounded"],
    "refreshCw": ["refresh_rounded"],
    "rotateCcw": ["replay_rounded", "refresh_rounded"],
    "plus": ["add_rounded"],
    "minus": ["remove_rounded"],
    "ellipsis": ["more_horiz_rounded"],
    "chevronsUpDown": ["unfold_more_rounded"],
    "eye": ["visibility_outlined"],
    "eyeOff": ["visibility_off_outlined"],
    "userRound": ["person_outline_rounded"],
    "library": ["collections_bookmark_outlined", "library_books_outlined"],
    "bookPlus": ["library_add_rounded"],
    "calendarClock": ["event_available_rounded", "new_releases_outlined"],
    "bellRing": ["notifications_active_outlined", "notifications_active_rounded"],
    "bellPlus": ["notification_add_outlined"],
    "slidersHorizontal": ["tune_rounded"],
    "clock": ["schedule_rounded", "calendar_month_rounded", "today_rounded", "timer_rounded"],
    "sparkles": ["auto_awesome_rounded"],
    "scrollText": ["history_edu_rounded", "auto_stories_rounded"],
    "history": ["history_rounded"],
    "messageCircleQuestionMark": ["psychology_alt_rounded"],
    "lightbulb": ["lightbulb_outline_rounded"],
    "userSearch": ["person_search_rounded"],
    "send": ["send_rounded"],
    "square": ["stop_rounded"],
    "volume2": ["volume_up_rounded"],
    "audioLines": ["graphic_eq_rounded"],
    "skipForward": ["skip_next_rounded"],
    "cloudOff": ["cloud_off_rounded"],
    "bookX": ["do_not_disturb_on_outlined"],
    "bookmark": ["bookmark_rounded"],
    "target": ["flag_rounded"],
    "quote": ["format_quote_rounded"],
    "flame": ["local_fire_department_rounded"],
    "star": ["star_outline_rounded"],
    "galaxy": ["auto_stories_rounded"],
    "fastForward": ["fast_forward_rounded"],
    # The CAWPILE slots replaced letters, so each is sized like the nearest Material icon.
    "drama": ["theater_comedy_rounded"],
    "cloudSun": ["wb_cloudy_rounded"],
    "penLine": ["edit_rounded"],
    "signpost": ["signpost_rounded"],
    "hatGlasses": ["masks_rounded"],
    "puzzle": ["extension_rounded"],
    "smile": ["sentiment_satisfied_rounded"],
    # Scene skip results, sized like the crossed-out eye they stand beside.
    "shieldCheck": ["visibility_off_outlined"],
    "shieldAlert": ["visibility_off_outlined"],
    # Lucide's older name for triangleAlert: its own glyph so a scan that failed
    # can show a different warning sign from the rest of the app.
    "alertTriangle": ["warning_amber_rounded"],
}


def codepoints(dart_file, pattern):
    return {name: int(value, 0) for name, value in re.findall(pattern, dart_file.read_text(encoding="utf-8"))}


def drawing(font, codepoint):
    """The width and height of a glyph's drawing, as shares of its box."""
    glyphs = font.getGlyphSet()
    pen = BoundsPen(glyphs)
    glyphs[font.getBestCmap()[codepoint]].draw(pen)
    x0, y0, x1, y1 = pen.bounds
    em = font["head"].unitsPerEm
    return (x1 - x0) / em, (y1 - y0) / em


def fit(ours, theirs):
    """The scale at which `ours` is no longer than `theirs` and covers no more."""
    (width, height), (their_width, their_height) = ours, theirs
    longer_side = max(their_width, their_height) / max(width, height)
    same_cover = ((their_width * their_height) / (width * height)) ** 0.5
    return min(longer_side, same_cover)


def main():
    args = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    args.add_argument("--flutter", required=True, type=Path, help="the Flutter SDK folder")
    args.add_argument("--lucide", required=True, type=Path, help="the lucide_icons_flutter package folder")
    opts = args.parse_args()

    material = TTFont(opts.flutter / "bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf")
    material_codes = codepoints(
        opts.flutter / "packages/flutter/lib/src/material/icons.dart",
        r"static const IconData (\w+) =\s*IconData\(\s*(0x[0-9a-f]+)",
    )
    lucide = TTFont(opts.lucide / "assets/lucide.ttf")
    lucide_codes = codepoints(
        opts.lucide / "lib/lucide_icons.dart",
        r"static const IconData (\w+) =\s*(?:const )?IconData\((\d+)",
    )
    em = lucide["head"].unitsPerEm
    ascent, descent = lucide["hhea"].ascent, lucide["hhea"].descent
    middle = (em / 2, (ascent + descent) / 2)
    source = lucide.getGlyphSet()

    glyphs = {".notdef": TTGlyphPen(None).glyph()}
    cmap = {}
    rows = []
    for offset, (name, stands_for) in enumerate(ICONS.items()):
        drawn = drawing(lucide, lucide_codes[name])
        scale = min(LARGEST, 1 / max(drawn), *(fit(drawn, drawing(material, material_codes[m])) for m in stands_for))
        if scale < SMALLEST:
            raise SystemExit(f"{name} would be drawn at {scale:.2f} of its size to stand in for {', '.join(stands_for)}")
        pen = TTGlyphPen(None)
        around_middle = Transform().translate(*middle).scale(scale).translate(-middle[0], -middle[1])
        source[lucide.getBestCmap()[lucide_codes[name]]].draw(TransformPen(pen, around_middle))
        glyphs[name] = pen.glyph()
        cmap[FIRST_CODEPOINT + offset] = name
        rows.append((name, FIRST_CODEPOINT + offset, scale, stands_for))

    builder = FontBuilder(em, isTTF=True)
    builder.setupGlyphOrder(list(glyphs))
    builder.setupCharacterMap(cmap)
    builder.setupGlyf(glyphs)
    # The left bearing has to be where the drawing starts: a renderer that
    # trusts it (FreeType, so Flutter) otherwise slides the icon to the left
    # edge of its box.
    outlines = builder.font["glyf"]
    builder.setupHorizontalMetrics(
        {name: (em, outlines[name].xMin if outlines[name].numberOfContours else 0) for name in glyphs}
    )
    builder.setupHorizontalHeader(ascent=ascent, descent=descent)
    builder.setupNameTable({"familyName": FAMILY, "styleName": "Regular"})
    builder.setupOS2(sTypoAscender=ascent, sTypoDescender=descent, usWinAscent=ascent, usWinDescent=abs(descent))
    builder.setupPost()
    # The same bytes for the same icons, whenever it is run.
    builder.font["head"].created = builder.font["head"].modified = 0
    FONT.parent.mkdir(parents=True, exist_ok=True)
    builder.save(FONT)

    lines = [
        "// Made by scripts/stacks/make_site_icons.py. Change the list there, not this file.",
        "",
        "import 'package:flutter/widgets.dart';",
        "",
        "/// The website's icons (Lucide), each drawn as large as the Material icon it",
        "/// replaced in the app, so a screen can swap one in without a size changing.",
        "abstract final class SiteIcons {",
        f"  static const _font = '{FAMILY}';",
    ]
    for name, code, scale, stands_for in rows:
        lines += [
            "",
            f"  /// Lucide `{name}` at {scale:.2f} of its size, for {', '.join(stands_for)}.",
            f"  static const IconData {name} = IconData(0x{code:04x}, fontFamily: _font);",
        ]
    lines += ["}", ""]
    DART.write_text("\n".join(lines), encoding="utf-8")
    print(f"site icons: {len(rows)} icons in {FONT} and {DART}")


if __name__ == "__main__":
    main()
