import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import keep


def entry(**more):
    return {"id": "pill", "name": "Pill", "kind": "feature", "area": "A", "what": "W", "files": ["mine.ts"], **more}


class Repo(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        env = {"GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull}
        env |= {f"GIT_{who}_{what}": "t@example.com" for who in ("AUTHOR", "COMMITTER") for what in ("NAME", "EMAIL")}
        env |= {"PR_TITLE": "", "PR_BODY": "", "PR_BRANCH": "", "GITHUB_STEP_SUMMARY": ""}
        for patcher in (mock.patch.object(keep, "ROOT", self.root), mock.patch.object(keep, "HERE", self.root / "must-keep"), mock.patch.dict(os.environ, env)):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.said = []
        patcher = mock.patch.object(keep, "say", lambda lines: self.said.extend(lines))
        patcher.start()
        self.addCleanup(patcher.stop)
        self.git("init", "-q", "-b", "main")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.root), *args], check=True, capture_output=True, text=True).stdout

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def put(self, value, folder="list"):
        self.write(f"must-keep/{folder}/{value['id']}.json", json.dumps(value))

    def commit(self, message="x"):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)

    def output(self):
        return "\n".join(self.said)


class Checking(Repo):
    def setUp(self):
        super().setUp()
        self.write("mine.ts", "mine")
        self.write("theirs.ts", "before()\nuse(\n  myHook\n)\nafter()\n")

    def check(self, value):
        self.put(value)
        return keep.run_check(None)

    def test_passes_when_everything_is_there(self):
        self.assertEqual(self.check(entry(contains=[{"file": "theirs.ts", "text": ["use( myHook )"]}])), 0)
        self.assertIn("1 of 1 kept", self.output())

    def test_an_empty_list_fails(self):
        self.assertEqual(keep.run_check(None), 1)

    def test_a_missing_file_fails(self):
        self.assertEqual(self.check(entry(files=["gone.ts"])), 1)
        self.assertIn("gone.ts is gone", self.output())

    def test_a_missing_hook_fails(self):
        self.assertEqual(self.check(entry(contains=[{"file": "theirs.ts", "text": ["otherHook"]}])), 1)

    def test_something_hidden_that_came_back_fails(self):
        self.assertEqual(self.check(entry(absent=[{"file": "theirs.ts", "text": ["myHook"]}])), 1)
        self.assertEqual(self.check(entry(absent=[{"file": "mine.ts"}])), 1)

    def test_a_hidden_thing_whose_file_moved_fails(self):
        self.assertEqual(self.check(entry(absent=[{"file": "moved.ts", "text": ["x"]}])), 1)

    def test_between_only_looks_at_that_part(self):
        rule = {"file": "theirs.ts", "text": ["myHook"]}
        self.assertEqual(self.check(entry(contains=[{**rule, "between": ["before()", "after()"]}])), 0)
        self.assertEqual(self.check(entry(contains=[{**rule, "between": ["before()", "use("]}])), 1)
        self.assertEqual(self.check(entry(contains=[{**rule, "between": ["nowhere", "use("]}])), 1)

    def test_an_entry_that_checks_nothing_fails(self):
        self.assertEqual(self.check(entry(files=[])), 1)

    def test_broken_json_fails(self):
        self.put(entry())
        self.write("must-keep/list/other.json", "{")
        self.assertEqual(keep.run_check(None), 1)


class ComparingWithMain(Repo):
    def setUp(self):
        super().setUp()
        self.write("mine.ts", "mine")
        self.write("also.ts", "also")
        self.put(entry(files=["mine.ts", "also.ts"]))
        self.put({**entry(), "id": "other"})
        self.commit()
        self.git("checkout", "-q", "-b", "work")

    def finish(self, title="", body="", branch="work"):
        self.commit()
        with mock.patch.dict(os.environ, {"PR_TITLE": title, "PR_BODY": body, "PR_BRANCH": branch}):
            return keep.run_check("main")

    def test_an_entry_cannot_just_disappear(self):
        (self.root / "must-keep/list/pill.json").unlink()
        self.assertEqual(self.finish(), 1)

    def test_an_entry_can_leave_when_it_says_who_asked(self):
        (self.root / "must-keep/list/pill.json").unlink()
        slip = {"id": "pill", "name": "Pill", "date": "2027-01-01", "asked": "Hads", "why": "not used"}
        self.put({**slip, "asked": ""}, "removed")
        self.assertEqual(self.finish(), 1)
        self.put(slip, "removed")
        self.assertEqual(self.finish(), 0)

    def test_checking_less_needs_a_reason(self):
        self.put(entry())
        self.assertEqual(self.finish(), 1)
        self.put(entry(history=["2027-01-01: also.ts moved into mine.ts"]))
        self.assertEqual(self.finish(), 0)

    def test_a_feature_needs_an_entry_or_a_reason(self):
        self.write("new.ts", "new")
        self.assertEqual(self.finish("feat: new"), 1)
        self.write("new.ts", "newer")
        self.assertEqual(self.finish("feat: new", "Must-keep: not needed, a typo"), 0)
        self.write("new.ts", "newest")
        self.assertEqual(self.finish("feat: new", "Must-keep: not needed,"), 1)
        self.write("new.ts", "a")
        self.assertEqual(self.finish("docs: new"), 0)
        self.write("new.ts", "b")
        self.assertEqual(self.finish("feat: official", branch="upstream-sync-2027-01-03"), 0)
        self.put({**entry(), "id": "new"})
        self.assertEqual(self.finish("feat: new"), 0)


class OfficialUpdates(Repo):
    def setUp(self):
        super().setUp()
        self.write("app.ts", "".join(f"line number {n}\n" for n in range(40)))
        self.commit("official 1")
        self.git("branch", "official")
        self.write("STACKS.md", "fork")
        self.write("mine.ts", "a file of my own\n")
        self.edit("line number 20", "line number 20\nmyOwnStatistics()")
        self.put(entry(watch=[{"file": "app.ts", "why": "own copy"}]))
        self.commit("fork")
        self.git("checkout", "-q", "official")

    def edit(self, old, new):
        self.write("app.ts", (self.root / "app.ts").read_text().replace(old + "\n", new + "\n"))

    def merge(self):
        self.commit("official 2")
        self.git("checkout", "-q", "-b", "upstream-sync-1", "main")
        subprocess.run(["git", "-C", str(self.root), "merge", "-q", "--no-commit", "--no-ff", "official"], capture_output=True)

    def test_reports_official_code_that_landed_beside_the_forks(self):
        self.edit("line number 18", "line number 18\nofficialStatistics()")
        self.merge()
        self.commit("merge")
        report = keep.sync_report("main", "HEAD")
        self.assertEqual([texts for _, texts in report["touched"]["app.ts"]], [["officialStatistics()"]])
        self.assertFalse(report["lost"])
        self.assertEqual(keep.run_sync("main", "HEAD"), 0)
        self.assertIn("own copy", self.output())

    def test_official_code_far_away_is_not_reported(self):
        self.edit("line number 2", "line number 2\nsomethingElse()")
        self.merge()
        self.commit("merge")
        self.assertFalse(keep.sync_report("main", "HEAD")["touched"])

    def test_reports_fork_lines_and_files_that_went_missing(self):
        self.edit("line number 2", "line number 2\nsomethingElse()")
        self.merge()
        self.edit("myOwnStatistics()", "officialStatistics()")
        (self.root / "mine.ts").unlink()
        self.commit("merge")
        report = keep.sync_report("main", "HEAD")
        self.assertEqual([piece for _, piece in report["lost"]["app.ts"]], ["myOwnStatistics()"])
        self.assertEqual(report["gone"], ["mine.ts"])
        with mock.patch.dict(os.environ, {"CI": "true"}):
            self.assertEqual(keep.run_sync("main", "HEAD"), 1)

    def test_an_ordinary_change_has_no_report(self):
        self.git("checkout", "-q", "-b", "work", "main")
        self.write("mine.ts", "changed\n")
        self.commit()
        self.assertIsNone(keep.sync_report("main", "HEAD"))


if __name__ == "__main__":
    unittest.main()
