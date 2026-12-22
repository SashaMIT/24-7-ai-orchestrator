"""Tests for remote-build.sh:

    python3 -m unittest discover -s scripts/tests
"""
import os
import subprocess
import time
import unittest

from lab_case import Lab, wait_for


def group_alive(pid):
    try:
        os.killpg(pid, 0)
        return True
    except (ProcessLookupError, PermissionError):
        return False


class RemoteBuild(Lab):
    def setUp(self):
        super().setUp()
        self.wt = self.folder("login")
        self.git("init", "-q")
        (self.wt / "src").mkdir()
        (self.wt / "src/a.txt").write_text("one\n")
        (self.wt / "src/b.txt").write_text("same\n")
        (self.wt / ".gitignore").write_text("target\n")
        self.git("add", ".")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-qm", "first")

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.wt), *args], check=True, env=self.env)

    def build(self, cmd, **env):
        """Every build in this file is followed by the question: is anything of it still running?"""
        result = self.run_script("remote-build.sh", "one", self.wt, cmd, **env)
        self.assertTrue(wait_for(lambda: not self.leftovers(), 5), f"left running: {self.leftovers()}")
        return result

    def copy(self):
        return next((self.root / "remote/lab-builds").iterdir())

    def log(self):
        return (self.root / "office/remote-build.log").read_text().splitlines()

    def test_output_exit_code_and_one_log_line(self):
        rc, out = self.build("cat src/a.txt; exit 4")
        self.assertEqual((rc, out), (4, "one\n"))
        self.assertEqual(len(self.log()), 1)
        self.assertIn("FAILED exit=4", self.log()[0])
        self.assertEqual(self.build("true")[0], 0)
        self.assertEqual(len(self.log()), 2)

    def test_changed_files_get_the_build_machines_time(self):
        self.build("mkdir -p target; echo keep > target/out")
        for f in ("a.txt", "b.txt"):
            os.utime(self.copy() / "src" / f, (1e9, 1e9))
        (self.wt / "src/a.txt").write_text("two\n")
        os.utime(self.wt / "src/a.txt", (5e8, 5e8))   # an edit that looks older than the last build
        (self.wt / "src/b.txt").touch()               # newer time, same content
        (self.copy() / "src/gone.txt").write_text("deleted at home\n")
        before = time.time() - 2
        rc, out = self.build("cat src/a.txt target/out")
        self.assertEqual((rc, out), (0, "two\nkeep\n"))
        self.assertGreater((self.copy() / "src/a.txt").stat().st_mtime, before)
        self.assertEqual((self.copy() / "src/b.txt").stat().st_mtime, 1e9)
        self.assertFalse((self.copy() / "src/gone.txt").exists())

    def test_an_edit_with_the_same_size_and_time_is_still_copied(self):
        self.build("true")
        there = self.copy() / "src/a.txt"
        (self.wt / "src/a.txt").write_text("two\n")   # as long as "one"
        t = there.stat().st_mtime
        os.utime(self.wt / "src/a.txt", (t, t))
        self.assertEqual(self.build("cat src/a.txt")[1], "two\n")

    def test_an_edit_made_while_waiting_is_built(self):
        go = self.root / "go"
        holder = self.start("place-lock.sh", "--folder", self.folder("other"), "one",
                            "bash", "-c", f"touch '{go}'; exec sleep 60")
        self.assertTrue(wait_for(go.exists))
        p = self.start("remote-build.sh", "one", self.wt, "cat src/a.txt")
        self.assertTrue(wait_for(lambda: "1 waiting" in self.status("one")))
        (self.wt / "src/a.txt").write_text("edited while waiting\n")
        holder.terminate()
        self.assertEqual(p.communicate(timeout=30)[0], "edited while waiting\n")
        self.assertIn("+edits OK", self.log()[0])

    def test_unreachable_machine_is_said_and_nothing_runs_here(self):
        (self.root / "down").touch()
        rc, out = self.build(f"touch '{self.root}/ran-somewhere'")
        self.assertEqual(rc, 90)
        self.assertIn("cannot be reached; nothing was built, here or there", out)
        self.assertFalse((self.root / "ran-somewhere").exists())
        self.assertIn("UNREACHABLE exit=90", self.log()[0])

    def test_wrapper_codes_never_come_from_the_command(self):
        for code in (75, 78, 90, 93, 255):
            self.assertEqual(self.build(f"exit {code}")[0], 1)
        self.assertEqual(self.build("exit 2")[0], 2)

    def test_refused_targets(self):
        for root in ("/", "..", "../lab-builds", "/data/../lab-builds", "lab-builds/..", "~", "$HOME/lab-builds", "builds"):
            rc, out = self.build("true", REMOTE_BUILD_ROOT=root)
            self.assertEqual(rc, 91, f"{root!r}: {out}")
        self.assertEqual(list((self.root / "remote").iterdir()), [])

    def test_a_remote_folder_we_did_not_make_is_left_alone(self):
        self.build("true")
        (self.copy() / ".lab-build-folder").unlink()
        (self.copy() / "precious").write_text("x")
        rc, out = self.build("true")
        self.assertEqual(rc, 91)
        self.assertIn("was not made by this script", out)
        self.assertTrue((self.copy() / "precious").exists())

    def test_excluded_folder_with_tracked_files_is_refused(self):
        for e in ("/src", "src", "a.txt"):
            rc, out = self.build("true", REMOTE_BUILD_EXCLUDES=f"/.git {e}")
            self.assertEqual(rc, 91, e)
            self.assertIn("holds tracked files", out)

    def test_not_a_work_folder(self):
        self.assertEqual(self.run_script("remote-build.sh", "one", self.root, "true")[0], 91)
        self.assertEqual(self.run_script("remote-build.sh", "one", self.wt / "src", "true")[0], 91)
        self.assertEqual(self.run_script("remote-build.sh", "one", self.root / "nowhere", "true")[0], 91)
        self.assertEqual(self.run_script("remote-build.sh", "-oX", self.wt, "true")[0], 91)

    def test_edit_during_the_run_is_reported(self):
        rc, out = self.build(f"echo later > '{self.wt}/src/a.txt'")
        self.assertEqual(rc, 0)
        self.assertIn("changed during the run", out)

    def test_cut_off_is_not_a_result(self):
        started = time.time()
        rc, out = self.build("sleep 30 & sleep 31", REMOTE_BUILD_MAX_SEC="2")
        self.assertEqual(rc, 93, out)
        self.assertLess(time.time() - started, 20)

    def test_a_time_limit_that_is_no_limit_is_refused(self):
        for limit in ("0", "soon", "-5"):
            self.assertEqual(self.build("true", REMOTE_BUILD_MAX_SEC=limit)[0], 91)

    def test_quotes_and_several_lines_arrive_as_written(self):
        cmd = """echo "it's" '$HOME' # a note\nprintf '%s\\n' "a  b" """
        self.assertEqual(self.build(cmd)[1], "it's $HOME\na  b\n")

    def test_a_leftover_helper_does_not_keep_the_run_open(self):
        started = time.time()
        self.assertEqual(self.build("sleep 40 & exit 0")[0], 0)
        self.assertLess(time.time() - started, 20)

    def test_stopping_it_stops_the_remote_command(self):
        p = self.start("remote-build.sh", "one", self.wt, "sleep 61.5")
        self.assertTrue(wait_for(lambda: list(self.root.glob("remote/lab-builds/*/.lab-build-pid"))))
        time.sleep(0.5)
        pid = int((self.copy() / ".lab-build-pid").read_text())
        p.terminate()
        self.assertEqual(p.wait(20), 143)

        self.assertTrue(wait_for(lambda: not group_alive(pid), 5))
        self.assertIn("STOPPED", self.log()[0])


if __name__ == "__main__":
    unittest.main()
