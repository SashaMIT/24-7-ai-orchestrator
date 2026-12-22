"""Tests for push-branch.sh: a real git remote in a temporary folder, and a stand-in for gh.

    python3 -m unittest discover -s scripts/tests
"""
import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
FAKE_GH = """#!/usr/bin/env bash
echo "$*" >> "$HOME/gh.log"
case "$1 $2" in
  "pr list") cat "$HOME/open-pr" 2>/dev/null || true ;;
  "pr create") [ -e "$HOME/gh-broken" ] && exit 1; echo "https://example.invalid/pull/7" ;;
esac
"""
ME = "owner@example.invalid"


class PushBranch(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name).resolve()
        self.office, self.wt = self.root / "office", self.root / "wt"
        self.office.mkdir()
        (self.root / "bin").mkdir()
        gh = self.root / "bin/gh"
        gh.write_text(FAKE_GH)
        gh.chmod(0o755)
        self.env = dict(os.environ, HOME=str(self.root), OFFICE=str(self.office), REPO_SLUG="YOUR_ORG/YOUR_REPO",
                        PATH=f"{self.root / 'bin'}:{os.environ['PATH']}", BRIEF_PRIVATE_EXTRA="Secretville",
                        GIT_CONFIG_NOSYSTEM="1", CHECK_CMD="true", REVIEWERS="maker:none alpha:none beta:none",
                        TEST_HOSTS="", PROMPT=str(SCRIPTS.parent / "templates/review-prompt.md"))
        subprocess.run(["git", "init", "-q", "--bare", str(self.root / "remote.git")], check=True, env=self.env)
        subprocess.run(["git", "init", "-q", str(self.wt)], check=True, env=self.env)
        for k, v in (("user.name", "Owner"), ("user.email", ME)):
            self.git("config", k, v)
        self.git("checkout", "-q", "-b", "main")
        self.commit("a.txt", "start\n")
        self.git("remote", "add", "origin", str(self.root / "remote.git"))
        self.git("push", "-q", "origin", "main")
        self.git("checkout", "-q", "-b", "goal/login")
        self.commit("a.txt", "start\nmore\n")
        self.body = self.root / "body.md"
        self.body.write_text("What it does, what is proven, limits.\n")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.wt), *args], check=True, env=self.env,
                              capture_output=True, text=True).stdout.strip()

    def commit(self, name, text, message="a change", **more):
        (self.wt / name).write_text(text)
        self.git("add", "-A")
        self.git(*[x for k, v in more.items() for x in ("-c", f"user.{k}={v}")], "commit", "-qm", message)

    def push(self, *args, branch="goal/login", **env):
        p = subprocess.run(["bash", str(SCRIPTS / "push-branch.sh"), str(self.wt), branch, *map(str, args)],
                           env=dict(self.env, **env), capture_output=True, text=True, stdin=subprocess.DEVNULL)
        return p.returncode, (self.office / "alerts.log").read_text().splitlines()[-1]

    def published(self):
        return subprocess.run(["git", "-C", str(self.root / "remote.git"), "for-each-ref", "--format=%(refname:short)"],
                              capture_output=True, text=True).stdout.split()

    def gh_log(self):
        f = self.root / "gh.log"
        return f.read_text() if f.exists() else ""

    def refused(self, why, *args, **kw):
        rc, line = self.push(*args, **kw)
        self.assertEqual(rc, 1, line)
        self.assertIn("REFUSED", line)
        self.assertIn(why, line)
        self.assertEqual(self.published(), ["main"], "a refusal publishes nothing")
        self.assertNotIn("pr create", self.gh_log())
        return line

    def test_plain_push(self):
        rc, line = self.push()
        self.assertEqual(rc, 0, line)
        self.assertIn("goal/login", self.published())
        self.assertEqual(self.gh_log(), "")

    def test_opens_then_updates_a_pull_request(self):
        rc, line = self.push("--pr", self.body, "--title", "Login")
        self.assertEqual(rc, 0, line)
        self.assertIn("pull request 7", line)
        self.assertIn("--draft", self.gh_log())
        (self.root / "open-pr").write_text("7\n")
        self.commit("a.txt", "again\n")
        rc, line = self.push("--pr", self.body, "--title", "Login")
        self.assertEqual(rc, 0, line)
        self.assertIn("pr edit 7", self.gh_log())
        self.assertEqual(self.gh_log().count("pr create"), 1)

    def test_starts_two_reviews_with_the_question(self):
        rc, line = self.push("--pr", self.body, "--title", "Login", "--review", "maker",
                             "--focus", "Can a signed-out person still read a page?", "--job", "login-r3")
        self.assertEqual(rc, 0, line)
        log = self.office / "alerts.log"
        end = time.time() + 20
        while time.time() < end and log.read_text().count("VERDICT login-r3") < 2:
            time.sleep(0.2)
        text = log.read_text()
        self.assertIn("ROUND login-r3 STARTED reviews=alpha:none,beta:none", text, "never the builder's own family")
        self.assertEqual(text.count("VERDICT login-r3"), 2)
        brief = (self.office / "briefs/login-r3.md").read_text()
        self.assertIn("Can a signed-out person still read a page?", brief)
        self.assertIn("what is proven", brief)

    def test_a_failed_pull_request_is_not_called_done(self):
        (self.root / "gh-broken").touch()
        rc, line = self.push("--pr", self.body, "--title", "Login")
        self.assertEqual(rc, 1)
        self.assertIn("FAILED", line)
        self.assertIn("is pushed, but no pull request", line)

    def test_uncommitted_changes(self):
        (self.wt / "new.txt").write_text("x")
        self.refused("uncommitted changes")

    def test_wrong_author(self):
        self.commit("b.txt", "x", email="somebody@example.invalid")
        line = self.refused("wrong author")
        self.assertNotIn("somebody", line)
        rc, line = self.push(COMMIT_AUTHOR_RE=r"@example\.invalid$")
        self.assertEqual(rc, 0, line)

    def test_private_words(self):
        self.refused("private word in: body", "--pr", self.private_body(), "--title", "Login")
        self.refused("title or question", "--pr", self.body, "--title", "Login for Secretville")
        self.commit("b.txt", "see Secretville\n")
        line = self.refused("private word in: changed files")
        self.assertNotIn("Secretville", line, "the log names the place, not the word")
        self.commit("b.txt", "clean again\n")
        self.refused("private word in: changed files")   # still in the history that would be published

    def private_body(self):
        b = self.root / "private.md"
        b.write_text(f"see {self.root}/notes\n")
        return b

    def test_private_word_in_a_message_or_file_name(self):
        self.commit("Secretville.txt", "x")
        self.refused("private word in: changed files")
        self.git("reset", "-q", "--hard", "HEAD~1")
        self.commit("b.txt", "x", message="for Secretville")
        self.refused("private word in: commit messages")

    def test_private_word_added_by_hand_in_a_merge(self):
        self.git("checkout", "-q", "-b", "side", "main")
        self.commit("side.txt", "x")
        self.git("checkout", "-q", "goal/login")
        self.git("merge", "-q", "--no-commit", "--no-ff", "side")
        self.commit("side.txt", "Secretville\n", message="merge")
        self.refused("private word in: changed files")

    def test_removing_a_private_word_that_is_already_public_is_fine(self):
        self.git("checkout", "-q", "main")
        self.commit("old.txt", "Secretville\n")
        self.git("push", "-q", "origin", "main")
        self.git("checkout", "-q", "-b", "goal/tidy")
        self.commit("old.txt", "a town\n")
        rc, line = self.push(branch="goal/tidy")
        self.assertEqual(rc, 0, line)

    def test_a_broken_pattern_refuses(self):
        self.refused("pattern does not work", BRIEF_PRIVATE_EXTRA="(")

    def test_the_built_in_pattern_says_no_and_yes(self):
        """The list is shared with run-review.sh, which must refuse a bad brief before any cloud call."""
        def review(text, **env):
            brief = self.root / "brief.md"
            brief.write_text(text + "\nEnd with VERDICT: PASS or VERDICT: HOLD\n")
            subprocess.run(["bash", str(SCRIPTS / "run-review.sh"), "alpha:none", "b1", str(brief)],
                           env=dict(self.env, **env), capture_output=True, stdin=subprocess.DEVNULL)
            return (self.office / "alerts.log").read_text().splitlines()[-1]
        for secret in (f"see {self.root}/notes", "ghp_" + "a" * 30, "sk-" + "b" * 30, "-----BEGIN PRIVATE" + " KEY-----"):
            self.assertIn("private pattern;", review(secret))
        self.assertIn("unknown reviewer kind", review("an ordinary brief"), "a clean brief gets past the check")
        self.assertIn("pattern does not work", review("an ordinary brief", BRIEF_PRIVATE_EXTRA="("))

    def test_hold_list_and_protected_names(self):
        (self.office / "hold-branches.txt").write_text("# branches nobody publishes\ngoal/login waits for the owner\n")
        self.refused("on hold: waits for the owner")
        self.refused("protected branch", branch="main")
        self.refused("private or security", branch="security/x")
        self.refused("worktree is not on", branch="goal/other")
        self.refused("not a plain branch name", branch="--force")

    def test_papers_are_checked_before_the_push(self):
        self.refused("body file missing", "--pr", self.root / "nowhere.md", "--title", "Login")
        self.refused("needs both", "--pr", self.body)
        self.refused("need both", "--review", "maker", "--spec", self.body)
        self.refused("check against", "--review", "maker", "--focus", "why?")
        self.refused("unknown option", "--force", "yes")
        self.refused("REPO_SLUG", "--pr", self.body, "--title", "Login", REPO_SLUG="")


if __name__ == "__main__":
    unittest.main()
