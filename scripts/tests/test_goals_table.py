"""Tests for goals-table.py: every reason to refuse a result, once each.

    python3 -m unittest discover -s scripts/tests
"""
import contextlib
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("goals_table", SCRIPTS / "goals-table.py")
goals_table = importlib.util.module_from_spec(spec)
spec.loader.exec_module(goals_table)

TEST = "acceptance/sign-in.sh"


class GoalsTable(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo, self.results = self.root / "repo", self.root / "results"
        self.repo.mkdir()
        self.results.mkdir()
        self.git("init", "-q")
        self.git("checkout", "-q", "-b", "main")
        self.first = self.commit("one", test="check one thing\n")
        self.goals([{"id": "sign-in", "title": "Sign in", "test_file": TEST}])
        self.n = 0

    def git(self, *args):
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.invalid",
                   GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.invalid")
        return subprocess.run(["git", "-C", str(self.repo), *args], check=True, capture_output=True,
                              text=True, env=env).stdout.strip()

    def commit(self, text, test=None):
        (self.repo / "product.txt").write_text(text)
        if test:
            (self.repo / TEST).parent.mkdir(exist_ok=True)
            (self.repo / TEST).write_text(test)
        self.git("add", "-A")
        self.git("commit", "-qm", text)
        return self.git("rev-parse", "HEAD")

    def goals(self, goals, **more):
        (self.root / "goals.json").write_text(json.dumps(dict({"main": "main", "systems": ["macos", "linux"], "goals": goals}, **more)))

    def result(self, system, at, result="PASS", **change):
        self.n += 1
        r = {"goal": "sign-in", "system": system, "commit": at, "test_file": TEST,
             "test_blob": self.git("rev-parse", f"{at}:{TEST}"), "result": result,
             "facts_expected": 2, "facts": [{"name": "yes", "answer": "right"}, {"name": "no", "answer": "right"}]}
        if result != "PASS":
            r["reason"] = "because"
        r.update(change)
        (self.results / f"{self.n}.json").write_text(json.dumps({k: v for k, v in r.items() if v is not None}))

    def run_table(self, *more):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = goals_table.main(["--repo", str(self.repo), "--goals", str(self.root / "goals.json"),
                                   "--results", str(self.results), *more])
        return rc, out.getvalue() + err.getvalue()

    def assert_closed(self, *more):
        rc, out = self.run_table(*more)
        self.assertIn("1 of 1 goals closed", out)
        return out

    def assert_open(self, why, *more):
        rc, out = self.run_table(*more)
        self.assertIn("0 of 1 goals closed", out)
        self.assertIn(why, out)
        return out

    def test_closed_when_every_system_passes_at_one_commit_on_main(self):
        self.result("macos", self.first)
        self.result("linux", self.first)
        self.assertIn(f"| Sign in | PASS | PASS | {self.first[:9]} | **yes** |", self.assert_closed())

    def test_no_run_at_all(self):
        self.assert_open("no run yet")

    def test_one_system_missing(self):
        self.result("macos", self.first)
        self.assert_open("linux: NO RESULT")

    def test_passes_at_two_different_commits_do_not_add_up(self):
        second = self.commit("two")
        self.result("macos", self.first)
        self.result("linux", second)
        self.assert_open("macos: NO RESULT")

    def test_commit_not_on_main(self):
        self.git("checkout", "-q", "-b", "side")
        side = self.commit("side")
        self.result("macos", side)
        self.result("linux", side)
        self.assertIn("| PASS | PASS |", self.assert_open("this commit is not on main"))

    def test_test_file_was_changed_for_the_run(self):
        self.result("macos", self.first)
        self.result("linux", self.first, test_blob="1" * 40)
        self.assert_open("the test that ran is not the one in that commit")

    def test_main_has_a_newer_test(self):
        self.result("macos", self.first)
        self.result("linux", self.first)
        self.assert_closed()
        self.commit("two", test="check two things\n")
        self.assert_open("main has another version of this test today")

    def test_another_test_file(self):
        self.result("macos", self.first)
        self.result("linux", self.first, test_file="acceptance/easy.sh")
        self.assert_open("ran another test")

    def test_unknown_commit(self):
        self.result("macos", self.first)
        self.result("linux", self.first, commit="2" * 40)
        self.assert_open("not in this repository")

    def test_a_pass_that_contradicts_itself(self):
        right = {"name": "yes", "answer": "right"}
        for facts, expected, why in (
                ([right, {"name": "no", "answer": "wrong"}], 2, 'but "no" was wrong'),
                ([right, {"name": "no", "answer": "not seen"}], 2, 'but "no" was not seen'),
                ([right, {"name": "no", "answer": "skipped"}], 2, "without a clear answer"),
                ([right], 215, "1 of 215 facts"),
                ([], 0, "without a list of facts"),
                (None, 2, "without a list of facts"),
                ([right], None, "without a list of facts")):
            with self.subTest(why):
                for f in self.results.iterdir():
                    f.unlink()
                self.result("macos", self.first)
                self.result("linux", self.first, facts=facts, facts_expected=expected)
                self.assert_open(why)

    def test_a_second_try_does_not_undo_a_fail(self):
        self.result("macos", self.first)
        self.result("linux", self.first, "FAIL")
        self.result("linux", self.first)
        self.assert_open("linux: FAIL")

    def test_doubt_never_hides_a_fail(self):
        self.result("macos", self.first)
        self.result("linux", self.first, "FAIL", test_blob="1" * 40, reason=None)
        self.assert_open("linux: FAIL")

    def test_not_connected(self):
        self.result("macos", self.first)
        self.result("linux", self.first, "NOT CONNECTED", reason="no button leads there")
        self.assertIn("no button leads there", self.assert_open("linux: NOT CONNECTED"))

    def test_newer_fail_opens_the_goal_but_newer_silence_does_not(self):
        self.result("macos", self.first)
        self.result("linux", self.first)
        second = self.commit("two")
        self.result("macos", second)
        self.assert_closed()
        self.result("linux", second, "FAIL")
        self.assert_open("linux: FAIL")
        third = self.commit("three")
        self.result("macos", third)
        self.result("linux", third)
        self.assert_closed()

    def test_reopened_is_said_once(self):
        state = ["--state", str(self.root / "state.json")]
        self.result("macos", self.first)
        self.result("linux", self.first)
        self.assertEqual(self.run_table(*state)[0], 0)
        self.result("linux", self.commit("two"), "FAIL")
        rc, out = self.run_table(*state)
        self.assertEqual(rc, 3)
        self.assertTrue(out.startswith("REOPENED: Sign in"))
        self.assertEqual(self.run_table(*state)[0], 0)

    def test_a_goal_may_need_fewer_systems(self):
        self.goals([{"id": "sign-in", "title": "Sign in", "test_file": TEST, "systems": ["macos"]}])
        self.result("macos", self.first)
        self.assert_closed()

    def test_unreadable_results_are_named_and_close_nothing(self):
        self.result("macos", self.first)
        (self.results / "broken.json").write_text("{")
        (self.results / "list.json").write_text("[]")
        self.result("windows", self.first)
        self.result("linux", self.first, "GREAT")
        out = self.assert_open("broken.json: not counted")
        self.assertIn("list.json: not counted", out)
        self.assertIn("is not in the goals file", out)
        self.assertIn("unknown result", out)

    def test_short_commit_id(self):
        self.result("macos", self.first)
        self.result("linux", self.first, commit=self.first[:9])
        self.assert_open("not a full commit id")

    def test_no_table_from_bad_input(self):
        self.goals([], main="main")
        self.assertEqual(self.run_table()[0], 2)
        self.goals([{"id": "a", "title": "A", "test_file": TEST}], main="nowhere")
        self.assertEqual(self.run_table()[0], 2)
        (self.root / "goals.json").write_text("{")
        self.assertEqual(self.run_table()[0], 2)

    def test_the_templates_fit_together(self):
        templates = SCRIPTS.parent / "templates"
        main, goals = goals_table.load_goals(templates / "goals.json")
        r = json.loads((templates / "goal-result.json").read_text())
        self.assertIn((r["goal"], r["test_file"]), [(g["id"], g["test_file"]) for g in goals])
        self.assertEqual(len(r["facts"]), r["facts_expected"])
        self.assertIsNone(goals_table.why_not_believed(r))


if __name__ == "__main__":
    unittest.main()
