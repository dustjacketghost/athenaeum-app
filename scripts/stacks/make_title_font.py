"""Makes assets/fonts/athenaeum_titles.ttf, the font of the app's titles and
big numbers (lib/stacks/brand/title_font.dart), from Marcellus.

    python3 scripts/stacks/make_title_font.py Marcellus-Regular.ttf

Marcellus: https://github.com/google/fonts/tree/main/ofl/marcellus

Needs fontTools. Three things change, the shapes do not:
- it draws 10% larger, because Marcellus is small for its size. The website
  does the same with size-adjust (client/src/assets/theme/heading-font.css);
- it says it is the heaviest weight. Marcellus has one weight, and Flutter
  would otherwise smear bold titles to fake a second one;
- its name, since the license reserves "Marcellus" for the unchanged font.
"""

import sys
from pathlib import Path

from fontTools.ttLib import TTFont

FAMILY = "Athenaeum Titles"
OUT = Path(__file__).resolve().parents[2] / "assets/fonts/athenaeum_titles.ttf"

font = TTFont(sys.argv[1])
font["head"].unitsPerEm = round(font["head"].unitsPerEm / 1.1)
font["OS/2"].usWeightClass = 900
names = {
    1: FAMILY,
    2: "Regular",
    3: f"{FAMILY} 1.0",
    4: FAMILY,
    6: FAMILY.replace(" ", ""),
    16: FAMILY,
    17: "Regular",
}
for record in list(font["name"].names):
    if record.nameID in names:
        record.string = names[record.nameID]
font.save(OUT)
print(f"{OUT.name}: {OUT.stat().st_size} bytes")
