"""Swaps Absorb's branding for the Athenaeum's in the app's text, at build time.

The build workflow runs this on a fresh checkout before `flutter gen-l10n`, so the
source files stay identical to Absorb's and its updates merge without clashes.
Run from the repo root: python3 scripts/stacks/rebrand.py

English text (lib/l10n/app_en.arb):
- the app's name becomes "Athenaeum";
- Absorb's own vocabulary ("Absorb", "Absorbing", "Fully Absorbed") becomes the
  plain wording ("Play", "Now Playing", "Finished") everywhere, so the result is
  the same whether or not the old "Classic wording" switch was on.

- the server is called by one name, "Athenaeum" like its website, where Absorb's
  text says "BookOrbit" or "Audiobookshelf" (SERVER_NAME);
- "E-book" becomes "Ebook", the spelling the rest of the app uses.

Some Dart, Kotlin and Android resource literals are swapped too (SOURCE_EDITS),
and every loading ring becomes the website's orbit spinner (orbit_spinners).
Left as Absorb on purpose: the absorb:// sign-in address (servers are set up
with it), the User-Agent and Android Auto's, Absorb's internal ids and package
names, the watch link, and the "Built on Absorb" credit in Settings.
"""

import json
import re
from pathlib import Path

APP_NAME = "Athenaeum"
# What the app calls the server it signs in to, as its website calls itself.
SERVER_NAME = "Athenaeum"
ARB = Path("lib/l10n/app_en.arb")

# Whole new English text for a few keys.
KEY_TEXT = {
    "appTitle": "ATHENAEUM",
    "absorb": "Play",
    "startScreenAbsorb": "Now Playing",
    "welcomeTagline": "For listening to and reading your Athenaeum library.",
    "welcomeAbsorbingTitle": "Now Playing",
    "welcomeAbsorbingIntro": "The books you're in the middle of live on the Now Playing tab.",
    "welcomeAbsorbButtonBullet": "Play button - start or carry on listening",
    "welcomeFullyAbsorbBullet": "Mark Finished - mark a book as finished",
    # Credit to the app this one is built on (GPL v3), with its donation link.
    "supportTheDev": "Built on Absorb",
    # Also credits the icon families that ask for it (scripts/stacks/icons/LICENSES.md).
    "buyMeACoffee": "Athenaeum is a modified copy of the Absorb app. Buy its developer a book. "
    "Icons include Solar by 480 Design and Font Awesome Free (CC BY 4.0).",
    # Sign-in has no server picker to point at (lib/stacks/signin).
    "authServerIsAudiobookshelf": f"This is an Audiobookshelf server. This app only signs in to {SERVER_NAME} servers.",
    # The website's name for asking for books (its BookOrbit update of 2026-12-30).
    "breqTitle": "Book Radar",
    "navHoldBookRequests": "Book Radar",
    "smartScopeUnsupportedRule": f"This rule can only be changed on the {SERVER_NAME} website. It's kept as it is.",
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

# Absorb's vocabulary to the plain words lib/services/wording.dart uses for
# "Classic wording", longest phrases first.
VOCAB = [
    ("Mark as Fully Absorbed?", "Mark as finished?"),
    ("Fully Absorb Series?", "Mark series finished?"),
    ("Fully Absorbed", "Finished"),
    ("Fully Absorb All", "Mark All Finished"),
    ("Fully Absorb", "Mark Finished"),
    ("Absorb Again", "Play Again"),
    ("Absorb Next", "Play Next"),
    ("Absorb Last", "Play Last"),
    ("Download to Absorb", "Download to Play"),
    ("Start Absorbing", "Start Listening"),
    ("Absorbing...", "Playing..."),
    ("Nothing absorbing yet", "Nothing playing yet"),
    ("Absorbing Cards", "Player Cards"),
    ("an absorbing card", "a player card"),
    ("absorbing card", "player card"),
    ("absorbing page", "Now Playing page"),
    ("absorbing queue", "Now Playing queue"),
    ("When absorbed", "When finished"),
    ("When Absorbed", "When Finished"),
    ("absorbed downloads", "finished downloads"),
    ("Absorbed Downloads", "Finished Downloads"),
    ("Absorbing", "Now Playing"),
]

# Text that keeps "absorb" on purpose: the absorb://oauth sign-in address and
# the credit to Absorb.
KEEP_KEYS = {"loginRedirectUri", "authSetRedirectUrisInfo", "authSetAddAbsorbRedirect", "supportTheDev", "buyMeACoffee"}

# Text that names the server software as a fact, or that the app never shows
# now that it only signs in to one kind of server.
SERVER_KEEP_KEYS = {"chapterSourceMigration", "sessionsUnsupported", "authServerIsBookOrbit", "loginBookOrbitPreview"}

SOURCE_EDITS = [
    ("lib/main.dart", "title: 'Absorb',", f'title: "{APP_NAME}",'),
    (
        "lib/services/audio_player_service.dart",
        "androidNotificationChannelName: 'Absorb',",
        f'androidNotificationChannelName: "{APP_NAME}",',
    ),
    ("lib/tv/tv_login_screen.dart", "Text('Absorb',", f'Text("{APP_NAME}",'),
    ("lib/tv/tv_pair_screen.dart", "Text('Absorb',", f'Text("{APP_NAME}",'),
    ("lib/tv/tv_shell.dart", "Text('Absorb ${ApiService", f"Text('{APP_NAME} ${{ApiService"),
    ("lib/widgets/auth_loading_screen.dart", "'A B S O R B',", '"ATHENAEUM",'),
    ("lib/widgets/card_button_config.dart", "'Remove from Absorbing'", '"Remove from Now Playing"'),
    # The names this phone's sessions show under in Stats and session lists.
    ("lib/services/api_service.dart", "return 'Absorb TV';", f'return "{APP_NAME} TV";'),
    ("lib/services/api_service.dart", "return 'Absorb Windows';", f'return "{APP_NAME} Windows";'),
    ("lib/services/api_service.dart", "return 'Absorb Mac';", f'return "{APP_NAME} Mac";'),
    ("lib/services/api_service.dart", "return 'Absorb Linux';", f'return "{APP_NAME} Linux";'),
    ("lib/services/api_service.dart", "    return 'Absorb';\n  }", f'    return "{APP_NAME}";\n  }}'),
    ("lib/services/api_service.dart", "'clientName': 'Absorb (ebook)',", f'\'clientName\': "{APP_NAME} (ebook)",'),
    (
        "lib/services/bookorbit_api_service.dart",
        "model.isEmpty ? 'Absorb' : 'Absorb on $model';",
        f'model.isEmpty ? "{APP_NAME}" : "{APP_NAME} on $model";',
    ),
    ("lib/services/bookorbit_api_service.dart", "name.isEmpty ? 'Absorb' : name;", f'name.isEmpty ? "{APP_NAME}" : name;'),
    ("lib/screens/auth_sessions_screen.dart", "startsWith('Absorb/')) return 'Absorb';", f"startsWith('Absorb/')) return \"{APP_NAME}\";"),
    ("lib/screens/admin_users_screen.dart", "'Absorb setup: $username'", f'"{APP_NAME} setup: $username"'),
    ("lib/services/setup_link_service.dart", "'Not an Absorb setup link'", f'"Not an {APP_NAME} setup link"'),
    # Shared logs: no "Send to" Absorb's support address.
    ("lib/services/log_service.dart", "=== Absorb Log", f"=== {APP_NAME} Log"),
    ("lib/services/log_service.dart", "subject: 'Absorb Log Report',", f'subject: "{APP_NAME} Log Report",'),
    ("lib/services/log_service.dart", "text: 'Send to: $supportEmail\\n\\n$info',", "text: info,"),
    ("lib/services/log_service.dart", "'Send to: $supportEmail\\n\\n$info\\n(No log", "'$info\\n(No log"),
    # Home screen widgets, casting notice and the "Open with" sign-in label.
    ("android/app/src/main/res/layout/now_playing_widget.xml", 'android:text="Absorb"', f'android:text="{APP_NAME}"'),
    ("android/app/src/main/res/layout/now_playing_widget_compact.xml", 'android:text="Absorb"', f'android:text="{APP_NAME}"'),
    (
        "android/app/src/main/kotlin/com/barnabas/absorb/NowPlayingWidget.kt",
        'R.id.widget_title, "Absorb")',
        f'R.id.widget_title, "{APP_NAME}")',
    ),
    (
        "android/app/src/main/kotlin/com/barnabas/absorb/NowPlayingWidgetCompact.kt",
        'R.id.widget_title, "Absorb")',
        f'R.id.widget_title, "{APP_NAME}")',
    ),
    ("android/app/src/main/res/layout/widget_card_player.xml", 'android:text="Absorb"', f'android:text="{APP_NAME}"'),
    ("android/app/src/main/res/layout/widget_continue_card.xml", 'android:text="Absorb"', f'android:text="{APP_NAME}"'),
    (
        "android/app/src/main/kotlin/com/barnabas/absorb/CardPlayerWidget.kt",
        'R.id.card_title, "Absorb")',
        f'R.id.card_title, "{APP_NAME}")',
    ),
    (
        "android/app/src/main/kotlin/com/barnabas/absorb/ContinueWidget.kt",
        'R.id.cont_title, "Absorb")',
        f'R.id.cont_title, "{APP_NAME}")',
    ),
    (
        "android/app/src/main/kotlin/com/barnabas/absorb/NowPlayingWidgetTiny.kt",
        'title.isNullOrEmpty()) "Absorb" else',
        f'title.isNullOrEmpty()) "{APP_NAME}" else',
    ),
    (
        "android/app/src/gms/kotlin/com/barnabas/absorb/CastForegroundService.kt",
        '"Keeps Absorb running',
        f'"Keeps {APP_NAME} running',
    ),
    (
        "android/app/src/gms/kotlin/com/barnabas/absorb/CastForegroundService.kt",
        '.setContentTitle("Absorb")',
        f'.setContentTitle("{APP_NAME}")',
    ),
    ("android/app/src/main/AndroidManifest.xml", 'android:label="Absorb sign-in"', f'android:label="{APP_NAME} sign-in"'),
    # The server's name on phone notifications and as where a session came from.
    (
        "lib/services/episode_notification_service.dart",
        "n.title.isEmpty ? 'BookOrbit' : n.title,",
        f'n.title.isEmpty ? "{SERVER_NAME}" : n.title,',
    ),
    (
        "lib/services/episode_notification_service.dart",
        "0x424FFFFF, 'BookOrbit', '$folded",
        f"0x424FFFFF, \"{SERVER_NAME}\", '$folded",
    ),
    ("lib/services/bookorbit_api_service.dart", "'web' => 'BookOrbit web',", f'\'web\' => "{SERVER_NAME} web",'),
    ("lib/services/bookorbit_api_service.dart", "        _ => 'BookOrbit',\n      };", f'        _ => "{SERVER_NAME}",\n      }};'),
    ("lib/screens/stats_screen.dart", "        _ => 'BookOrbit',\n      };", f'        _ => "{SERVER_NAME}",\n      }};'),
    ("lib/screens/reading_log_screen.dart", "        _ => 'BookOrbit',\n      };", f'        _ => "{SERVER_NAME}",\n      }};'),
]

# The Absorb companion is a separate server container, so it keeps its own name.
NAME = re.compile(r"\bAbsorb\b(?! companion)")
SERVER = re.compile(r"\b(?:BookOrbit|Audiobookshelf)\b")
ARTICLE = re.compile(r"\b([Aa])n? (?=(?:BookOrbit|Audiobookshelf)\b)")
SENTENCE_START = re.compile(r"(^|[.!?] )Absorb\b(?! companion)")
# "Ebook" is the spelling most of the app and the website use.
EBOOK = re.compile(r"\b([Ee])-book")


def server_text(value):
    """One name for the server. Where the same text also names the app, the
    app becomes "the app", since both would otherwise read "Athenaeum"."""
    if not SERVER.search(value):
        return value
    value = SENTENCE_START.sub(r"\1The app", value)
    value = NAME.sub("the app", value)
    article = "an" if SERVER_NAME[0] in "AEIOU" else "a"
    value = ARTICLE.sub(lambda m: ("A" if m.group(1) == "A" else "a") + article[1:] + " ", value)
    return SERVER.sub(SERVER_NAME, value)


def rebrand_text(key, value):
    if key in KEY_TEXT:
        return KEY_TEXT[key]
    if key in FIXED:
        old, new = FIXED[key]
        value = value.replace(old, new)
    if key in KEEP_KEYS:
        return value
    for old, new in VOCAB:
        value = value.replace(old, new)
    if key not in SERVER_KEEP_KEYS:
        value = server_text(value)
    value = EBOOK.sub(r"\1book", value)
    return NAME.sub(APP_NAME, value)


def rebrand_arb():
    data = json.loads(ARB.read_text(encoding="utf-8"))
    missing = [k for k in [*KEY_TEXT, *FIXED, *KEEP_KEYS] if k not in data]
    if missing:
        raise SystemExit(f"rebrand: keys not found in {ARB}: {', '.join(missing)}")
    changed = 0
    left = []
    for key, value in data.items():
        if key.startswith("@") or not isinstance(value, str):
            continue
        data[key] = rebrand_text(key, value)
        changed += data[key] != value
        if key not in KEEP_KEYS and re.search("absorb(?! companion)", data[key], re.I):
            left.append(key)
    ARB.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for key in left:
        # A new Absorb string the rules above don't cover: still builds, flagged in CI.
        print(f"::warning::rebrand: '{key}' still says Absorb: {data[key]}")
    return changed


def rebrand_source():
    for path, old, new in SOURCE_EDITS:
        file = Path(path)
        text = file.read_text(encoding="utf-8")
        if old not in text and new not in text:
            raise SystemExit(f"rebrand: expected text not found in {path}: {old}")
        file.write_text(text.replace(old, new), encoding="utf-8")


SPINNER = Path("lib/stacks/brand/orbit_spinner.dart")
RING = re.compile(r"\bCircularProgressIndicator\(")
MATERIAL = "import 'package:flutter/material.dart';\n"


def orbit_spinners():
    """Every loading ring in the app becomes the orbit spinner, new Absorb screens
    included. OrbitSpinner itself keeps the ring where it shows progress."""
    changed = 0
    for file in sorted(Path("lib").rglob("*.dart")):
        if file == SPINNER:
            continue
        text = file.read_text(encoding="utf-8")
        text, rings = RING.subn("OrbitSpinner(", text)
        if not rings:
            continue
        if MATERIAL not in text:
            raise SystemExit(f"rebrand: cannot add the spinner's import to {file}")
        text = text.replace(MATERIAL, MATERIAL + "import 'package:absorb/stacks/brand/orbit_spinner.dart';\n", 1)
        file.write_text(text, encoding="utf-8")
        changed += rings
    return changed


if __name__ == "__main__":
    count = rebrand_arb()
    rebrand_source()
    spinners = orbit_spinners()
    print(f"rebrand: rebranded {count} English strings, {len(SOURCE_EDITS)} source texts and {spinners} spinners")
