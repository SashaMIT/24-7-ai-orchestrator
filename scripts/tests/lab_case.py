"""What the tests of place-lock.sh and remote-build.sh share. No packages, no network, no
second machine.

"ssh" is replaced by a small script that runs the command in another folder of this
machine, so real rsync, real locks and real process groups are used.
"""
import os
import signal
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
FAKE_SSH = """#!/usr/bin/env bash
while [ "$1" = -o ]; do shift 2; done
shift                                     # the host name
[ -e "$FAKE_REMOTE/../down" ] && exit 255 # the machine cannot be reached
cd "$FAKE_REMOTE" && HOME="$FAKE_REMOTE" exec bash -c "$*"
"""


def wait_for(check, seconds=20):
    end = time.time() + seconds
    while time.time() < end:
        if check():
            return True
        time.sleep(0.1)
    return False


class Lab(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.addCleanup(self.nothing_left_running)   # runs after every job of the test was stopped
        self.root = Path(self.tmp.name).resolve()
        for d in ("office", "remote", "bin", "work"):
            (self.root / d).mkdir()
        ssh = self.root / "bin" / "ssh"
        ssh.write_text(FAKE_SSH)
        ssh.chmod(0o755)
        self.env = dict(os.environ, OFFICE=str(self.root / "office"), FAKE_REMOTE=str(self.root / "remote"),
                        PATH=f"{self.root / 'bin'}:{os.environ['PATH']}", HOME=str(self.root),
                        PLACE_POLL_SEC="1", PLACES="big=2 one=1")
        self.env.pop("PLACE_LOCK_HELD", None)

    def start(self, script, *args, **env):
        p = subprocess.Popen(["bash", str(SCRIPTS / script), *map(str, args)], env=dict(self.env, **env),
                             stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.addCleanup(self.stop, p)
        return p

    def stop(self, p):
        if p.poll() is None:
            p.terminate()   # not kill: the script has to stop its own command
        try:
            p.wait(20)
        finally:
            p.stdout.close()

    def leftovers(self):
        """Processes that still work inside this test's folder, or name it."""
        found = subprocess.run(["lsof", "-a", "-d", "cwd", "-Fpn", "-u", str(os.getuid())],
                               capture_output=True, text=True).stdout.splitlines()
        inside, pid = [], ""
        for line in found:
            if line.startswith("p"):
                pid = line[1:]
            elif line.startswith("n") and line[1:].startswith(str(self.root)):
                inside.append(pid)
        return inside

    def nothing_left_running(self):
        """A script that starts background work has to be asked this after every single test."""
        if not wait_for(lambda: not self.leftovers(), 5):
            pids = self.leftovers()
            for pid in pids:
                os.kill(int(pid), signal.SIGKILL)
            self.fail(f"the test left {len(pids)} processes running")

    def run_script(self, script, *args, **env):
        p = self.start(script, *args, **env)
        out = p.communicate(timeout=60)[0]
        return p.returncode, out

    def folder(self, name):
        f = self.root / "work" / name
        f.mkdir(exist_ok=True)
        return f

    def status(self, machine="big"):
        return self.run_script("place-lock.sh", "--status", machine)[1]
