"""Tests for stale-procs.py and with-owner.pl: python3 -m unittest discover -s scripts/tests"""
import importlib.util
import os
import shutil
import subprocess
import time
import unittest

from lab_case import SCRIPTS, Lab, wait_for

spec = importlib.util.spec_from_file_location("stale_procs", SCRIPTS / "stale-procs.py")
stale = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stale)
PROGRAM = "/home/x/work/target/debug/deps/server-1 some::test --exact"


def alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False


class StaleProcs(Lab):
    def test_who_is_stale(self):
        for row, want in [("5 1 25:18:38 27:18.61 " + PROGRAM, "kill"), ("5 1 01-01:18:38 27:18.61 " + PROGRAM, "kill"),
                          ("5 1 05:00 0:01 " + PROGRAM, None), ("5 77 14:47:54 881:49.04 " + PROGRAM, "kill"),
                          ("5 77 01:20:00 80:00.00 " + PROGRAM, None),
                          ("5 77 09:20:00 80:00 /opt/bin/server --home /x/debug/deps/", None),
                          ("5 7 07:14:08 0:05 /home/x/node/bin/node scripts/page.test.mjs", "kill"),
                          ("5 7 07:14:08 0:05 node --test scripts/a.test.mjs scripts/b.test.mjs", "kill"),
                          ("5 1 07:14:08 0:05 /opt/node/bin/node /srv/app/server.mjs", None),
                          ("5 77 04:00:00 0:01 /home/x/bin/cargo test -p a", "report"),
                          ("5 1 04:00:00 0:01 bash /home/x/run.sh /x/debug/deps/a", None)]:
            self.assertEqual(stale.judge(row)[0], want, row)

    def test_it_ends_the_forgotten_one_and_only_that(self):
        deps = self.root / "work/target/debug/deps"
        deps.mkdir(parents=True)
        forgotten = shutil.copy(shutil.which("perl"), deps / "server-1")
        other = subprocess.Popen(["perl", "-e", "sleep 60"])
        started = subprocess.run(["sh", "-c", f"'{forgotten}' -e 'sleep 60' > /dev/null 2>&1 & echo $!"],
                                 capture_output=True, text=True)
        pid = int(started.stdout)
        try:
            time.sleep(2)
            env = dict(self.env, TEST_HOSTS="local", STALE_ORPHAN_SECS="1", STALE_TEST_SECS="1")
            out = subprocess.run(["python3", str(SCRIPTS / "stale-procs.py")], env=env, capture_output=True, text=True).stdout
            if str(pid) not in out:
                self.skipTest("this system runs a copied perl under another name")
            self.assertTrue(alive(pid), "without --kill it only tells")
            subprocess.run(["python3", str(SCRIPTS / "stale-procs.py"), "--kill"], env=env, check=True, capture_output=True)
            self.assertTrue(wait_for(lambda: not alive(pid)))
            self.assertIsNone(other.poll())
        finally:
            other.kill()
            other.wait()
            if alive(pid):
                os.kill(pid, 9)

    def owned(self, seconds, script):
        return subprocess.run(["perl", str(SCRIPTS / "with-owner.pl"), str(seconds), "sh", "-c", script],
                              capture_output=True, text=True, timeout=40)

    def test_the_guard_keeps_the_exit_code_and_ends_what_was_started(self):
        run = self.owned(30, "sleep 60 > /dev/null 2>&1 & echo $!; exit 3")
        self.assertEqual(run.returncode, 3, run.stderr)
        self.assertTrue(wait_for(lambda: not alive(int(run.stdout))))

    def test_the_guard_ends_a_run_that_takes_too_long(self):
        run = self.owned(1, "sleep 60 > /dev/null 2>&1 & echo $!; sleep 60")
        self.assertEqual(run.returncode, 124)
        self.assertTrue(wait_for(lambda: not alive(int(run.stdout))))

    def test_the_guard_ends_a_run_that_lost_its_owner(self):
        note = self.root / "pid"
        subprocess.run(["sh", "-c", f"perl '{SCRIPTS}/with-owner.pl' 60 sh -c 'echo $$ > {note}; exec sleep 60' > /dev/null 2>&1 & sleep 1"], check=True)
        pid = int(note.read_text())
        self.assertTrue(wait_for(lambda: not alive(pid), 20))


if __name__ == "__main__":
    unittest.main()
