"""Tests for place-lock.sh:

    python3 -m unittest discover -s scripts/tests
"""
import os
import signal
import subprocess
import time
import unittest

from lab_case import SCRIPTS, Lab, wait_for


class PlaceLock(Lab):
    def hold(self, machine, folder):
        """Start a job that keeps its place until it is stopped."""
        go = self.root / f"started-{machine}-{folder}"
        p = self.start("place-lock.sh", "--folder", self.folder(folder), machine,
                       "bash", "-c", f"echo $$ > '{go}.new'; mv '{go}.new' '{go}'; exec sleep 60")
        return p, go

    def test_exit_code_and_input_pass_through(self):
        p = subprocess.run(["bash", str(SCRIPTS / "place-lock.sh"), "big", "bash", "-c", "cat; exit 7"],
                           input="hello", env=self.env, capture_output=True, text=True)
        self.assertEqual((p.returncode, p.stdout), (7, "hello"))

    def test_n_places_and_no_more(self):
        a, ga = self.hold("big", "a")
        b, gb = self.hold("big", "b")
        self.assertTrue(wait_for(lambda: ga.exists() and gb.exists()), "two jobs run side by side")
        c, gc = self.hold("big", "c")
        self.assertTrue(wait_for(lambda: "1 waiting" in self.status()))
        self.assertFalse(gc.exists(), "the third waits")
        self.assertIn("2 of 2 places in use", self.status())
        a.terminate()
        self.assertTrue(wait_for(gc.exists), "and runs when a place is free")

    def test_a_killed_holder_frees_its_place(self):
        a, ga = self.hold("one", "a")
        self.assertTrue(wait_for(ga.exists))
        self.assertIn("1 of 1 places in use", self.status("one"))
        a.send_signal(signal.SIGKILL)   # no clean-up can run; the lock file stays
        a.wait()
        os.kill(int(ga.read_text()), signal.SIGTERM)   # the command itself outlives a kill -9 of the lock
        self.assertTrue((self.root / "office/locks/one.place-1.lock").exists())
        self.assertIn("0 of 1 places in use", self.status("one"))
        self.assertEqual(self.run_script("place-lock.sh", "one", "true")[0], 0)

    def test_a_leftover_helper_does_not_keep_the_place(self):
        rc, _ = self.run_script("place-lock.sh", "one", "bash", "-c", "sleep 3 > /dev/null 2>&1 & exit 0")
        self.assertEqual(rc, 0)
        self.assertIn("0 of 1 places in use", self.status("one"))

    def test_one_folder_never_gets_two_places(self):
        a, ga = self.hold("big", "same")
        self.assertTrue(wait_for(ga.exists))
        link = self.root / "work" / "link"
        link.symlink_to(self.folder("same"))   # another spelling of the same folder
        second = self.root / "second"
        p = self.start("place-lock.sh", "--folder", link, "big", "touch", second)
        self.assertTrue(wait_for(lambda: "1 waiting" in self.status()))
        time.sleep(2)
        self.assertFalse(second.exists())
        self.assertIn("1 of 2 places in use", self.status(), "it takes no place while it waits")
        a.terminate()
        self.assertEqual(p.wait(20), 0)
        self.assertTrue(second.exists())

    def test_stopping_the_lock_stops_the_command(self):
        a, ga = self.hold("one", "a")
        self.assertTrue(wait_for(ga.exists))
        a.terminate()
        self.assertEqual(a.wait(10), 143)

    def test_hold_flag(self):
        locks = self.root / "office/locks"
        locks.mkdir()
        (locks / "one.hold").touch()
        p = self.start("place-lock.sh", "one", "touch", self.root / "ran")
        time.sleep(2)
        self.assertFalse((self.root / "ran").exists())
        (locks / "one.hold").unlink()
        self.assertEqual(p.wait(20), 0)

    def test_refusals(self):
        self.assertEqual(self.run_script("place-lock.sh", "one")[0], 78)
        self.assertEqual(self.run_script("place-lock.sh", "../x", "true")[0], 78)
        self.assertEqual(self.run_script("place-lock.sh", "one", "true", PLACES="one=many")[0], 78)
        self.assertEqual(self.run_script("place-lock.sh", "one", "true", PLACE_LOCK_HELD="big|/x")[0], 78)


if __name__ == "__main__":
    unittest.main()
