#!/usr/bin/env python3
"""Takes screenshots of the app's main screens before and after a change, and compares them.

  python3 must-keep/screens/app.py --website ../athenaeum --before origin/main --after HEAD --out /tmp/screens

Builds both versions for the browser, signs them in to the website's made-up library (website.py in
the website's repository starts it) and photographs the screens in app.json. Look at <out>/changes:
report.md and one picture per changed screen.

The icons show as Absorb draws them: the chosen ones are drawn in at the real build. What only a
phone does (notifications, widgets, Android Auto) can't be seen here.
"""

import argparse
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
started = time.time()


def say(text):
    print(f"[{int(time.time() - started):4d}s] {text}", flush=True)


def run(*args, cwd):
    done = subprocess.run([str(a) for a in args], cwd=cwd, capture_output=True, text=True)
    if done.returncode:
        raise SystemExit(f"{' '.join(map(str, args))} failed\n{done.stdout[-3000:]}\n{done.stderr[-3000:]}")
    return done.stdout.strip()


def build(ref, folder):
    wanted = run("git", "rev-parse", f"{ref}^{{commit}}", cwd=ROOT)
    if folder.exists() and run("git", "rev-parse", "HEAD", cwd=folder) != wanted:
        run("git", "worktree", "remove", "--force", folder, cwd=ROOT)
    if (folder / "build/web/main.dart.js").exists():
        return
    if not folder.exists():
        run("git", "worktree", "add", "--detach", folder, wanted, cwd=ROOT)
    run("git", "checkout", "--", ".", cwd=folder)
    run("python3", "scripts/stacks/rebrand.py", cwd=folder)
    run("flutter", "pub", "get", cwd=folder)
    run("flutter", "gen-l10n", cwd=folder)
    # Fonts and the drawing engine come with the build: the cloud can't fetch them from Google.
    run("flutter", "build", "web", "--release", "--no-tree-shake-icons", "--no-web-resources-cdn", cwd=folder)
    say(f"{folder.name}: built")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--website", required=True, type=Path, help="a copy of the website's repository")
    parser.add_argument("--before", default="origin/main")
    parser.add_argument("--after", default="HEAD")
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    out = args.out.resolve()
    if out.is_relative_to(ROOT):
        raise SystemExit("Pick a folder outside the repository")
    out.mkdir(parents=True, exist_ok=True)
    build(args.before, out / "before")
    build(args.after, out / "after")

    script = args.website.resolve() / "must-keep/screens/website.py"
    site = subprocess.Popen([sys.executable, script, "--serve", "before", "--out", out / "website"], stdout=subprocess.PIPE, text=True, start_new_session=True)
    try:
        address = None
        for line in site.stdout:
            print(line, end="", flush=True)
            if line.startswith("http://"):
                address = line.split()[0]
                break
        if not address:
            raise SystemExit("The website did not start")
        for name in ("before", "after"):
            shutil.rmtree(out / "shots" / name, ignore_errors=True)
            subprocess.run(["node", str(HERE / "shoot-app.mjs"), str(out / name / "build/web"), address, str(out / "shots" / name)], check=True)
            say(f"{name}: screens taken")
    finally:
        if site.poll() is None:
            os.kill(site.pid, signal.SIGTERM)
            site.wait(60)
    shutil.rmtree(out / "changes", ignore_errors=True)
    return subprocess.run(["node", str(HERE / "compare.mjs"), str(out / "shots/before"), str(out / "shots/after"), str(out / "changes")]).returncode


if __name__ == "__main__":
    sys.exit(main())
