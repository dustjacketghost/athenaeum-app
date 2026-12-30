# Screenshots before and after

A text check can't see how a page looks, so an official update also compares pictures of the main screens. Everything runs on this computer with a made-up reader and made-up books.

**Website**, from its repository (about 8 minutes, most of it building):

```
apt-get update && apt-get install -y postgresql-16-pgvector
python3 must-keep/screens/website.py --before origin/main --after HEAD --out /tmp/screens
```

**App**, from its repository, with a copy of the website's repository at hand (about 15 minutes; it runs the website on its `origin/main`):

```
python3 must-keep/screens/app.py --website ../athenaeum --before origin/main --after HEAD --out /tmp/appscreens
```

Run them in the background. Then open `<out>/changes/report.md` and **look at every picture beside it**: before is on the left, after on the right, and what changed is tinted.
For each difference, ask whether the official update meant it. If it didn't, or if it touches something on the list, put the fork's version back.

## Differences that mean nothing

- Website: the order of "Discover Something New" on the dashboard, "Scanned ... ago" in a library, and the times in Backups, Jobs and History.
- App: the times in Notifications.

"Not taken" means that a screen couldn't be reached. Find out why: the button may be gone.

## Adding a screen

Add it to `website.json` (an address, and optionally something to click or hover) or `app.json` (what to tap, by the name a screen reader says; `New name|Old name` finds either).
`compare.mjs` and this file are the same in both repositories: change both together.
The app's pictures show Absorb's icons, because the chosen ones are drawn in at the real build. What only a phone does (notifications, widgets, Android Auto) isn't covered.
