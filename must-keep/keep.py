#!/usr/bin/env python3
"""Keeps this fork's own features from going missing. See README.md beside this file.

  keep.py check                          every entry in list/ still holds
  keep.py check --base origin/main       also compares the list with the one on main
  keep.py sync --base origin/main        what an official update did to the fork's own code
  keep.py draft --base origin/main       the checks for a new entry, from your branch's changes

Only the Python standard library is used, and nothing from the repository is run.
"""

import argparse
import fnmatch
import json
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
FOLDER = HERE.name
KINDS = ("feature", "decision")
ENTRY_KEYS = {"id", "name", "kind", "area", "what", "prs", "since", "files", "contains", "absent", "watch", "look", "history"}
SYNC_BRANCHES = ("upstream-sync-", "absorb-sync-")
NOT_NEEDED = re.compile(r"^\W*must-keep:\s*not needed\W+(\S.*)$", re.I | re.M)
NEAR = 4
# Only the fork has these, so a commit without any of them is the official project's own.
FORK_ONLY = (f"{FOLDER}/keep.py", "STACKS.md", "client/fork-brand/rebrand.mjs", ".github/workflows/fork-publish-latest.yml")


def git(*args, check=True):
    done = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, errors="replace")
    if check and done.returncode:
        raise SystemExit(f"git {' '.join(args)} failed: {done.stderr.strip()}")
    return done.stdout


def read_many(ref, names):
    """{name: text} for the files that exist at ref, read in one go."""
    names = list(names)
    asked = "".join(f"{ref}:{n}\n" for n in names).encode()
    done = subprocess.run(["git", "-C", str(ROOT), "cat-file", "--batch"], input=asked, capture_output=True, check=True).stdout
    out, at = {}, 0
    for name in names:
        end = done.index(b"\n", at)
        header = done[at:end].decode("utf-8", "replace")
        at = end + 1
        if header.endswith(" missing"):
            continue
        size = int(header.rsplit(" ", 1)[1])
        out[name] = done[at : at + size].decode("utf-8", "replace")
        at += size + 1
    return out


def squash(text):
    return re.sub(r"\s+", " ", text).strip()


def as_list(value):
    return value if isinstance(value, list) else [value]


# --- the list -------------------------------------------------------------


def parse_entries(texts):
    """texts: {file name: JSON text}. Returns ({id: entry}, [problems])."""
    entries, problems = {}, []
    for name, text in sorted(texts.items()):
        try:
            entry = json.loads(text)
        except json.JSONDecodeError as error:
            problems.append(f"{name} is not valid JSON: {error}")
            continue
        if entry.get("id") != Path(name).stem:
            problems.append(f"{name}: its id must be the file's name")
            continue
        entries[entry["id"]] = entry
    return entries, problems


def read_folder(folder):
    path = HERE / folder
    return {p.name: p.read_text("utf-8") for p in path.glob("*.json")} if path.is_dir() else {}


def read_folder_at(ref, folder):
    names = git("ls-tree", "--name-only", ref, f"{FOLDER}/{folder}/", check=False).split()
    return {Path(n).name: text for n, text in read_many(ref, [n for n in names if n.endswith(".json")]).items()}


def shape_problems(entry):
    found = []
    for key in ("name", "area", "what"):
        if not str(entry.get(key, "")).strip():
            found.append(f"needs a {key}")
    if entry.get("kind") not in KINDS:
        found.append(f"kind must be one of {', '.join(KINDS)}")
    unknown = set(entry) - ENTRY_KEYS
    if unknown:
        found.append(f"unknown keys: {', '.join(sorted(unknown))}")
    if not (entry.get("files") or entry.get("contains") or entry.get("absent")):
        found.append("checks nothing: give it files, contains or absent")
    for key in ("contains", "absent"):
        for rule in entry.get(key, []):
            if not rule.get("file") or not (rule.get("text") or key == "absent"):
                found.append(f"a {key} rule needs a file and a text")
    return found


# --- checking one entry ---------------------------------------------------


class Tree:
    def __init__(self, root, names=None):
        self.root = Path(root)
        self.names = names if names is not None else git("ls-files", "-co", "--exclude-standard").splitlines()
        self.names = [n for n in self.names if (self.root / n).is_file()]
        self.known = set(self.names)
        self.cache = {}

    def has(self, pattern):
        if pattern in self.known:
            return True
        return any(c in pattern for c in "*?") and any(fnmatch.fnmatchcase(n, pattern) for n in self.names)

    def text(self, name):
        if name not in self.known:
            return None
        if name not in self.cache:
            self.cache[name] = squash((self.root / name).read_text("utf-8", errors="replace"))
        return self.cache[name]


def section(text, between):
    """The part of text from the first marker up to the next one, or None if a marker is gone."""
    start = text.find(squash(between[0]))
    if start < 0:
        return None
    end = text.find(squash(between[1]), start + len(squash(between[0])))
    return None if end < 0 else text[start:end]


def broken(entry, tree):
    """What this entry says must be there and is not (or must not be and is)."""
    found = [f"{name} is gone" for name in entry.get("files", []) if not tree.has(name)]
    for key in ("contains", "absent"):
        for rule in entry.get(key, []):
            name, wanted = rule["file"], [squash(t) for t in as_list(rule.get("text", []))]
            text = tree.text(name)
            if not wanted:
                if text is not None:
                    found.append(f"{name} is back")
                continue
            if text is None:
                found.append(f"{name} is gone")
                continue
            if rule.get("between"):
                text = section(text, rule["between"])
                if text is None:
                    found.append(f"{name}: can't find the part from `{rule['between'][0]}` to `{rule['between'][1]}`")
                    continue
            for piece in wanted:
                if key == "contains" and piece not in text:
                    found.append(f"{name} no longer has `{piece}`")
                if key == "absent" and piece in text:
                    found.append(f"{name} has `{piece}` again")
    return found


def checks_of(entry):
    """Every single thing an entry checks, to see what a change to it dropped."""
    out = {f"file {name}" for name in entry.get("files", [])}
    for key in ("contains", "absent"):
        for rule in entry.get(key, []):
            for piece in as_list(rule.get("text", [])) or [""]:
                out.add(f"{key} {rule['file']}: {squash(piece)}")
    return out


# --- comparing with main --------------------------------------------------


def compare(old, new, removed):
    """Entries that left the list, or check less than before, without the paperwork."""
    problems, notes = [], []
    for key, before in old.items():
        after = new.get(key)
        if after is None:
            slip = removed.get(key, {})
            if all(str(slip.get(k, "")).strip() for k in ("name", "date", "asked", "why")):
                notes.append(f"**{slip['name']}** was taken off the list. Asked by {slip['asked']}, {slip['date']}: {slip['why']}")
            else:
                problems.append(f"**{before['name']}** (`{key}`) left the list without a complete `{FOLDER}/removed/{key}.json` saying who asked for it")
            continue
        lost = sorted(checks_of(before) - checks_of(after))
        if lost:
            fresh = after.get("history", [])[len(before.get("history", [])):]
            if fresh:
                notes.append(f"**{after['name']}** is checked differently now: " + "; ".join(squash(str(h)) for h in fresh))
            else:
                problems.append(f"**{after['name']}** (`{key}`) no longer checks `{lost[0]}`{f' and {len(lost) - 1} more' if len(lost) > 1 else ''}. Say why with a new line in its history")
    return problems, notes


def needs_entry(title, body, branch, changed):
    """Why this pull request has to touch the list, or None."""
    if branch.startswith(SYNC_BRANCHES) or not re.match(r"(feat|fix)\b", title):
        return None
    if any(re.match(rf"{re.escape(FOLDER)}/(list|removed)/", name) for name in changed):
        return None
    if NOT_NEEDED.search(body or ""):
        return None
    return (
        f"This change isn't on the must-keep list. Add or update an entry in `{FOLDER}/list/`, or put a line "
        "`Must-keep: not needed, <why>` in the pull request's description and run this check again"
    )


# --- what an official update did -----------------------------------------


def patch(old, new):
    """{file: ([(new line number, text)] added, [(old start, old count, added texts)] hunks)}"""
    out, name, added, hunks, at = {}, None, [], [], 0
    for line in git("diff", "--no-color", "--no-renames", "--no-ext-diff", "-U0", old, new).splitlines():
        if line.startswith("diff --git "):
            name = line.rsplit(" b/", 1)[-1]
            added, hunks = [], []
            out[name] = (added, hunks)
            in_hunk = False
        elif line.startswith("@@"):
            m = re.match(r"@@ -(\d+)(?:,(\d+))? \+(\d+)", line)
            at = int(m[3])
            hunks.append((int(m[1]), int(m[2] or 1), []))
            in_hunk = True
        elif name and in_hunk and line.startswith("+"):
            added.append((at, line[1:]))
            hunks[-1][2].append(line[1:])
            at += 1
    return out


SKIP = re.compile(
    r"(^|/)(pnpm-lock\.yaml|pubspec\.lock|.*_snapshot\.json|_journal\.json|app_localizations.*\.dart|fork-migrations\.ts)$"
    r"|\.(png|webp|jpg|ttf|woff2|svg|snap)$|(^|/)locales/(?!en\.json)|(^|/)l10n/(?!app_en\.arb)"
)
TRIVIAL = re.compile(r"^[\s\W]*$|^\s*(return|else|try|break|continue|import .*|\} from .*|//.*|\*.*|/\*.*|#.*)\W*$")


def blobs_at(ref):
    rows = (line.split("\t", 1) for line in git("-c", "core.quotePath=false", "ls-tree", "-r", ref).splitlines())
    return {name: meta.split()[2] for meta, name in rows}


def official_tip(commits):
    """The newest official commit merged within these commits, or None."""
    for line in git("rev-list", "--topo-order", "--merges", "--parents", commits).splitlines():
        for parent in line.split()[2:]:
            if not git("ls-tree", "--name-only", parent, *FORK_ONLY).strip():
                return parent
    return None


def sync_report(base, head):
    """Compares the fork's own code before (base) and after (head) an official update."""
    after_official = official_tip(f"{base}..{head}")
    if not after_official:
        return None
    before_official = git("merge-base", base, after_official).strip()
    if before_official == after_official:
        return None
    ours = patch(before_official, base)
    theirs = patch(before_official, after_official)
    landed = patch(base, head)
    head_files = set(blobs_at(head))
    official_files = set(blobs_at(before_official))

    before_blobs, blobs = blobs_at(base), set(blobs_at(head).values())
    gone_files = sorted(
        n for n in ours if n not in official_files and n not in head_files and n in before_blobs and before_blobs[n] not in blobs
    )
    lost, touched = defaultdict(list), defaultdict(list)
    suspects = {}
    after = read_many(head, [n for n in landed if n in head_files and not SKIP.search(n)])
    for name, (added, _) in ours.items():
        if SKIP.search(name) or name not in landed or name in gone_files:
            continue
        now = Counter(squash(t) for t in after.get(name, "").splitlines())
        for number, text in added:
            piece = squash(text)
            if TRIVIAL.match(text) or len(piece) < 8:
                continue
            if now[piece]:
                now[piece] -= 1
            else:
                suspects.setdefault(name, []).append((number, piece))
        mine = {number for number, _ in added}
        if name in official_files and name in theirs:
            for start, count, texts in landed[name][1]:
                span = range(start - NEAR, start + max(count, 1) + NEAR)
                fresh = [squash(t) for t in texts if not TRIVIAL.match(t)]
                if fresh and mine.intersection(span):
                    touched[name].append((start, fresh))
    if suspects:
        everywhere = {squash(t) for text in after.values() for t in text.splitlines()}
        for name, rows in suspects.items():
            for number, piece in rows:
                if piece not in everywhere:
                    lost[name].append((number, piece))
    return {"official": (before_official, after_official), "theirs": set(theirs), "gone": gone_files, "lost": lost, "touched": touched}


# --- writing entries ------------------------------------------------------

WORD = re.compile(r"[A-Za-z_$][\w$-]{7,}")
OFFICIAL_TEST = re.compile(r"\.(test|spec|e2e-spec)\.\w+$|_test\.dart$|(^|/)(test|__tests__|fixtures)/")


def draft(old, new, official):
    """(files, contains) that hold on to what old..new added and is still here.

    For a change to an official file it picks a name the official version doesn't use, which
    survives reformatting and stands for the whole hook.
    """
    changes = {n: added for n, (added, _) in patch(old, new).items() if not SKIP.search(n) and (ROOT / n).is_file()}
    theirs = read_many(official, changes)
    files, contains = [], []
    for name, added in changes.items():
        if name.startswith(f"{FOLDER}/"):
            continue
        if name not in theirs:
            files.append((len(added), name))
            continue
        if OFFICIAL_TEST.search(name):
            continue
        text = (ROOT / name).read_text("utf-8", errors="replace")
        now, official_lines = {squash(t) for t in text.splitlines()}, {squash(t) for t in theirs[name].splitlines()}
        mine = [squash(t) for _, t in added if len(squash(t)) > 7 and squash(t) in now and squash(t) not in official_lines]
        mine = [t for t in mine if not t.startswith(("//", "*", "/*", "<!--", "# "))]
        if not mine:
            continue
        official_words = set(WORD.findall(theirs[name]))
        words = Counter(w.strip("-") for t in mine for w in WORD.findall(t) if w not in official_words)
        words = [w for w, _ in sorted(words.items(), key=lambda kv: (-min(kv[1], 3), not re.search(r"[a-z][A-Z]|_", kv[0]), -len(kv[0])))]
        texts = [t for t in mine if not TRIVIAL.match(t)]
        want = 1 if len(mine) < 12 else 2 if len(mine) < 50 else 3
        picked = words[:want] or sorted(texts, key=len, reverse=True)[:1]
        if picked:
            contains.append({"file": name, "text": picked})
    tests = [n for _, n in sorted(files, reverse=True) if OFFICIAL_TEST.search(n)]
    code = [n for _, n in sorted(files, reverse=True) if not OFFICIAL_TEST.search(n)]
    return sorted(code[:6] + tests[:3]), sorted(contains, key=lambda rule: rule["file"])


# --- commands -------------------------------------------------------------


def say(lines):
    text = "\n".join(lines)
    print(text)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as out:
            out.write(text + "\n")


def run_check(base):
    entries, problems = parse_entries(read_folder("list"))
    removed, more = parse_entries(read_folder("removed"))
    problems += more
    tree = Tree(ROOT)
    missing = []
    for entry in entries.values():
        wrong = shape_problems(entry)
        problems += [f"`{entry['id']}` {w}" for w in wrong]
        if not wrong:
            found = broken(entry, tree)
            if found:
                missing.append((entry, found))
    problems += [f"`{key}` is both on the list and removed" for key in entries if key in removed]
    notes = []
    if base:
        old, _ = parse_entries(read_folder_at(base, "list"))
        lost, notes = compare(old, entries, removed)
        problems += lost
        title = os.environ.get("PR_TITLE", "")
        if title:
            changed = git("diff", "--name-only", f"{base}...HEAD").splitlines()
            why = needs_entry(title, os.environ.get("PR_BODY", ""), os.environ.get("PR_BRANCH", ""), changed)
            problems += [why] if why else []
    kept = len(entries) - len(missing)
    lines = [f"## Must keep: {kept} of {len(entries)} kept", ""]
    for entry, found in missing:
        lines += [f"### Missing: {entry['name']}", "", entry["what"], ""] + [f"- {f}" for f in found] + [""]
    if problems:
        lines += ["### The list itself", ""] + [f"- {p}" for p in problems] + [""]
    if notes:
        lines += ["### Changed on the list", ""] + [f"- {n}" for n in notes] + [""]
    say(lines)
    return 1 if missing or problems or not entries else 0


def run_sync(base, head):
    report = sync_report(base, head)
    if report is None:
        say(["## Official update: nothing merged here", ""])
        return 0
    entries, _ = parse_entries(read_folder("list"))
    owners = defaultdict(list)
    for entry in entries.values():
        for name in {r["file"] for k in ("contains", "absent") for r in entry.get(k, [])}:
            owners[name].append(entry["name"])

    def heading(name):
        return f"- `{name}`" + (f" ({', '.join(owners[name][:4])}{' and more' if len(owners[name]) > 4 else ''})" if owners.get(name) else "")

    lines = ["## What the official update did to the fork's own code", ""]
    lines += [f"Official code went from `{report['official'][0][:9]}` to `{report['official'][1][:9]}`. Go through every line below.", ""]
    if report["gone"]:
        lines += ["### Fork files that are gone", ""] + [f"- {n}" for n in report["gone"]] + [""]
    total = sum(map(len, report["lost"].values()))
    lines += [f"### Fork lines that are gone ({total})", ""]
    for name, rows in sorted(report["lost"].items()):
        lines += [heading(name)] + [f"  - {number}: `{piece[:160]}`" for number, piece in rows]
    total = sum(map(len, report["touched"].values()))
    lines += ["", f"### New code right beside the fork's ({total})", "", "It may merge cleanly and still take over, as Absorb's Stats did on December 21.", ""]
    for name, rows in sorted(report["touched"].items()):
        lines += [heading(name)] + [f"  - {start}: `{' / '.join(fresh)[:200]}`" for start, fresh in rows]
    watched = [(e, w) for e in entries.values() for w in e.get("watch", []) if w["file"] in report["theirs"]]
    lines += ["", f"### Official files the fork has its own copy of ({len(watched)})", ""]
    lines += [f"- `{w['file']}` changed ({e['name']}): {w['why']}" for e, w in watched] + [""]
    say(lines)
    return 1 if report["gone"] and os.environ.get("CI") and not all_explained(report["gone"], entries) else 0


def all_explained(gone, entries):
    told = json.dumps([e.get("history", []) for e in entries.values()]) + json.dumps(list(read_folder("removed").values()))
    return all(name in told for name in gone)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("check")
    p.add_argument("--base", help="the main branch to compare the list with")
    p = sub.add_parser("sync")
    p.add_argument("--base", required=True)
    p.add_argument("--head", default="HEAD")
    p = sub.add_parser("draft")
    p.add_argument("--base", required=True, help="where your branch started")
    p.add_argument("--head", default="HEAD")
    args = parser.parse_args()
    if args.command == "check":
        return run_check(args.base)
    if args.command == "sync":
        return run_sync(args.base, args.head)
    official = official_tip(args.head)
    if not official:
        raise SystemExit("No official update in this history. Run git fetch --unshallow first.")
    files, contains = draft(git("merge-base", args.base, args.head).strip(), args.head, official)
    print(json.dumps({"files": files, "contains": contains}, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
