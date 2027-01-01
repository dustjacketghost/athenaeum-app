"""Makes assets/fonts/ui/*.ttf, the fonts of Settings > Appearance > Fonts
(lib/stacks/brand/app_font.dart), and their license texts.

    python3 scripts/stacks/make_ui_fonts.py

They are the website's interface fonts (packages/types/src/theme.ts,
INTERFACE_FONT_IDS), in the Latin and Latin Extended letters Google Fonts
serves; the phone's own font draws any other. Needs fontTools. Only the names
inside the files change, as the licenses ask, and Marcellus is drawn 10% larger
like the titles (make_title_font.py), because it is small for its size.
"""

import io
import re
import urllib.request
from pathlib import Path

from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/fonts/ui"
LICENSES = ROOT / "scripts/stacks/ui_font_licenses.txt"
OFL = (ROOT / "scripts/stacks/title_font_license.txt").read_text()
OFL = OFL[OFL.index("This Font Software is licensed under the SIL"):].strip()
UFL = (ROOT / "scripts/stacks/ubuntu_font_license.txt").read_text().strip()

FONTS = {
    "atkinson": "Atkinson Hyperlegible Next",
    "google-sans": "Google Sans",
    "lexend": "Lexend",
    "manrope": "Manrope",
    "montserrat": "Montserrat",
    "nunito": "Nunito",
    "quicksand": "Quicksand",
    "raleway": "Raleway",
    "ubuntu": "Ubuntu",
    "source-serif": "Source Serif 4",
    "marcellus": "Marcellus",
}
# Marcellus has one weight; Flutter draws its bold.
WEIGHTS = {"ubuntu": [400, 500, 700], "marcellus": [400]}
STYLES = {400: "Regular", 500: "Medium", 600: "SemiBold", 700: "Bold"}


def get(url):
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read()


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    texts = []
    for number, (key, name) in enumerate(FONTS.items(), 1):
        weights = WEIGHTS.get(key, list(STYLES))
        css = get(
            "https://fonts.googleapis.com/css?family="
            f"{name.replace(' ', '+')}:{','.join(map(str, weights))}&subset=latin,latin-ext"
        ).decode()
        found = dict(re.findall(r"font-weight: (\d+);\s*src: url\(([^)]+\.ttf)\)", css))
        # Ubuntu's license wants its name kept, with "derivative X" added.
        family = "Ubuntu derivative Athenaeum" if key == "ubuntu" else f"Athenaeum UI {number}"
        copyright_line = None
        for weight in weights:
            font = TTFont(io.BytesIO(get(found[str(weight)])))
            copyright_line = copyright_line or font["name"].getDebugName(0)
            style = STYLES[weight]
            names = {
                1: family if weight in (400, 700) else f"{family} {style}",
                2: style if weight in (400, 700) else "Regular",
                3: f"{family} {style} 1.0",
                4: f"{family} {style}",
                6: f"{family.replace(' ', '')}-{style}",
                16: family,
                17: style,
            }
            for record in list(font["name"].names):
                if record.nameID in names:
                    record.string = names[record.nameID]
            font["OS/2"].usWeightClass = weight
            if key == "marcellus":
                font["head"].unitsPerEm = round(font["head"].unitsPerEm / 1.1)
            path = OUT / f"{key}-{weight}.ttf"
            font.save(path)
            print(f"{path.name}: {path.stat().st_size} bytes")
        texts.append(
            f"{name}\n\nOne of the app's fonts (assets/fonts/ui/{key}-*.ttf). Its shapes are the\n"
            f"same; the name inside the files was changed{', and it is drawn 10% larger' if key == 'marcellus' else ''}.\n\n"
            f"{copyright_line}\n\n{UFL if key == 'ubuntu' else OFL}\n"
        )
    LICENSES.write_text(("\n" + "-" * 80 + "\n").join(texts))


main()
