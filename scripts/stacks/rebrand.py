"""Swaps the app's own name for "Athenaeum" in the English text, at build time.

The build workflow runs this on a fresh checkout before `flutter gen-l10n`, so the
source files stay identical to Absorb's and its updates merge without clashes.
Run from the repo root: python3 scripts/stacks/rebrand.py
"""

import json
import re
from pathlib import Path

APP_NAME = "Athenaeum"
ARB = Path("lib/l10n/app_en.arb")

# These keys use "Absorb" as the play-button verb, not as the app's name.
VERB_KEYS = {
    "absorb",
    "absorbAgain",
    "absorbNext",
    "absorbLast",
    "fullyAbsorbAction",
    "fullyAbsorbSeries",
    "startScreenAbsorb",
    "welcomeAbsorbButtonBullet",
    "welcomeFullyAbsorbBullet",
    "downloadToAbsorb",
    "syncSettingsServerUrlHint",
}
FIXED = {
    "narrationDownloadStarted": ("Tap Absorb", "Tap Play"),
    # The Athenaeum's icons (lib/stacks/app_icons.dart).
    "appIconClassic": ("Classic", "Twilight purple"),
    "appIconLight": ("Light", "Celestial indigo"),
    "appIconPurple": ("Purple", "Amethyst and rose"),
    "appIconSky": ("Sky", "Midnight teal"),
    "appIconYellow": ("Yellow", "Royal cobalt"),
    "appIconOrange": ("Orange", "Cosmic plum"),
}

DART_LITERALS = [
    ("lib/main.dart", "title: 'Absorb',", f'title: "{APP_NAME}",'),
    (
        "lib/services/audio_player_service.dart",
        "androidNotificationChannelName: 'Absorb',",
        f'androidNotificationChannelName: "{APP_NAME}",',
    ),
    ("lib/tv/tv_login_screen.dart", "Text('Absorb',", f'Text("{APP_NAME}",'),
    ("lib/tv/tv_pair_screen.dart", "Text('Absorb',", f'Text("{APP_NAME}",'),
]

NAME = re.compile(r"\bAbsorb\b")


def rebrand_arb():
    data = json.loads(ARB.read_text(encoding="utf-8"))
    changed = 0
    for key, value in data.items():
        if key.startswith("@") or not isinstance(value, str):
            continue
        if key in FIXED:
            old, new = FIXED[key]
            data[key] = value.replace(old, new)
        elif key not in VERB_KEYS:
            data[key] = NAME.sub(APP_NAME, value)
        changed += data[key] != value
    ARB.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return changed


def rebrand_dart():
    for path, old, new in DART_LITERALS:
        file = Path(path)
        text = file.read_text(encoding="utf-8")
        if old not in text and new not in text:
            raise SystemExit(f"rebrand: expected text not found in {path}: {old}")
        file.write_text(text.replace(old, new), encoding="utf-8")


if __name__ == "__main__":
    count = rebrand_arb()
    rebrand_dart()
    print(f"rebrand: renamed the app in {count} English strings")
