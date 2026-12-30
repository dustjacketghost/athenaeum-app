# Must keep

Everything Hads added to or decided about this fork, so an official update can't quietly undo it.
The same `keep.py` lives in both repositories (`athenaeum` and `athenaeum-app`): change both together.

- `list/` has one file per feature or decision.
- `removed/` has one file per entry Hads asked to take off the list.
- `keep.py` checks the list. GitHub runs it on every pull request, and a merge is blocked while anything is missing.

## The rules

1. Every change adds or updates its entry here before it merges.
2. **Only Hads' own words take something off the list.** An official update, a cleanup or a better idea is never a reason by itself.
3. When the check fails, put the feature back. Don't edit the entry to make it pass, unless the feature is still there under another name.
4. Every official update reports how many entries were kept and names anything it repaired.

## An entry

```json
{
  "id": "skimmed-hidden",
  "name": "Skimmed is hidden",
  "kind": "decision",
  "area": "Reading",
  "what": "The Skimmed status isn't offered anywhere. Books that have it keep it.",
  "prs": [203],
  "since": "2026-12-12",
  "files": ["a/file/only/the/fork/has.ts"],
  "contains": [
    { "file": "an/official/file.ts", "text": ["the fork's hook in it"] }
  ],
  "absent": [
    { "file": "an/official/file.vue", "text": ["what Hads had removed"] }
  ],
  "watch": [
    {
      "file": "an/official/screen.vue",
      "why": "the fork shows its own copy of this screen"
    }
  ],
  "look": "What to look at on screen, when the code can't tell",
  "history": [
    "2027-01-10: now checks the new file, the feature moved there (#340)"
  ]
}
```

- `kind` is `feature`, or `decision` for something hidden, removed or deliberately left as it was.
- `files` must exist. `contains` text must be in the file, `absent` text must not. Line breaks and spacing don't matter.
- An `absent` rule without `text` means the whole file must stay away.
- `between: ["start", "end"]` limits a rule to the part of the file between two pieces of text.
- `watch` never fails. It tells the next official update to look when that file changes.

Pick a short piece of code that is the feature's hook, such as the name of the fork's own function where an official screen calls it.
`python3 must-keep/keep.py draft --base origin/main` suggests `files` and `contains` from your branch.

## Changing the list

- **New feature:** add its file to `list/`.
- **Changed feature:** update its entry. If it now checks less than before, add a line to `history` that says why.
- **Taken off:** move it to `removed/<id>.json` with only `id`, `name`, `date`, `asked` (who, and where they said so) and `why`.
- **Nothing to keep** (a typo, a build fix): write `Must-keep: not needed, <why>` on its own line in the pull request's description, then run the check again.

Pull requests named `feat` or `fix` have to do one of these. Official updates (`upstream-sync-*`, `absorb-sync-*`) don't, but may not lose anything.

## After merging an official update

Run these on the sync branch:

```
git fetch origin main
python3 must-keep/keep.py check --base origin/main
python3 must-keep/keep.py sync --base origin/main
```

`check` must say that everything is kept. `sync` then lists what the update did to the fork's own code. Go through every line:

- **Fork files and lines that are gone.** Put them back, unless they moved or an official version now does the same thing. If the official version replaces something Hads chose, ask first.
- **New code right beside the fork's.** This is where a clean merge can still change what happens: official code that runs before the fork's, or instead of it. Read both.
- **Official files the fork has its own copy of.** Bring over what the fork's copy needs.

Then compare pictures of the main screens from before and after, as [screens/README.md](screens/README.md) says, because no text check can see how a page looks.
