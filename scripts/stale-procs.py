#!/usr/bin/env python3
"""stale-procs.py: end test programs that nobody waits for any more, on every test machine.

    python3 scripts/stale-procs.py            # list them
    python3 scripts/stale-procs.py --kill     # end them; run this every 10 minutes

Problem it solves: a stopped run can leave its test programs behind on another machine. Ours kept
processor cores busy for up to 25 hours. No alarm rang, because we counted "busy" as "working" (docs/07).

A test program is a file that cargo built under .../debug/deps or .../release/deps. It is stale when
  * its parent is gone (process 1 adopted it) and it is older than STALE_ORPHAN_SECS (600), or
  * it is older than STALE_TEST_SECS (5400). Set this to about three times your longest honest test program.
A cargo command older than STALE_CARGO_SECS (10800) is only reported: somebody may want it. Nothing else is
touched. Another build tool needs its own two patterns, TEST and CARGO below.
Before a program is ended its command is compared again, so a reused process number never hits a stranger.

Settings (environment or lab.env): TEST_HOSTS, ssh names separated by spaces, or "local"; OFFICE for alerts.log.
"""
import os, re, shlex, subprocess, sys, time
from pathlib import Path

OFFICE = Path(os.environ.get("OFFICE", Path.home() / "office"))
# A program that cargo built for a test, or node running test scripts (page tests hung for 7 to 14 hours here).
TEST = re.compile(r"^/\S+/(?:debug|release)/deps/\S+|^(?:\S*/)?node (?:--test )?(?:\S+ )*?\S*scripts/\S+\.mjs\b")
CARGO = re.compile(r"^\S*/cargo (?:test|build|check|clippy|rustc|run)\b")
ORPHAN, OLD, CARGO_OLD = (int(os.environ.get(name, default)) for name, default in
                          (("STALE_ORPHAN_SECS", 600), ("STALE_TEST_SECS", 5400), ("STALE_CARGO_SECS", 10800)))
LIST = "LC_ALL=C ps -axo pid=,ppid=,etime=,time=,args="


def seconds(text):
    days, _, rest = text.rpartition("-")
    value = 0
    for part in rest.split(":"):
        value = value * 60 + float(part)
    return int(value) + int(days or 0) * 86400


def judge(row):
    """'kill', 'report' or None, and why, for one line of ps."""
    pid, ppid, age, cpu, args = row.split(None, 4)
    age = seconds(age)
    if TEST.match(args):
        if ppid == "1" and age >= ORPHAN:
            return "kill", "its run is gone"
        if age >= OLD:
            return "kill", "longer than 90 minutes"
    elif CARGO.match(args) and age >= CARGO_OLD:
        return "report", "cargo for more than 3 hours"
    return None, ""


def hosts():
    names = os.environ.get("TEST_HOSTS")
    if names is None and (OFFICE / "lab.env").exists():
        names = subprocess.run(["bash", "-c", '. "$1"; echo "${TEST_HOSTS:-}"', "_", str(OFFICE / "lab.env")],
                               capture_output=True, text=True).stdout
    return (names or "local").split()


def on(host, command):
    where = ["sh", "-c", command] if host == "local" else ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", host, command]
    return subprocess.run(where, capture_output=True, text=True, timeout=45, stdin=subprocess.DEVNULL)


def main():
    kill, bad = "--kill" in sys.argv[1:], 0
    for name in hosts():
        try:
            result = on(name, LIST)
        except subprocess.TimeoutExpired:
            result = None
        if result is None or result.returncode:
            print(f"{name}: not reachable, not checked")
            continue
        ended = []
        for line in filter(str.strip, result.stdout.splitlines()):
            try:
                what, why = judge(line)
            except ValueError:
                continue
            pid, _, age, cpu, args = line.split(None, 4)
            if what == "report":
                bad += 1
                print(f"ACTION: {name}: {why}: {pid} {age} {args[:110]}")
            elif what == "kill":
                bad += 1
                if not kill:
                    print(f"ACTION: {name}: stale test program ({why}): {pid} age {age} cpu {cpu} {args[:110]}")
                    continue
                same = f'[ "$(LC_ALL=C ps -o args= -p {pid})" = {shlex.quote(args)} ]'
                done = on(name, f"{same} || exit 7; kill {pid}; for i in 1 2 3 4 5; do sleep 1; {same} || exit 0; done; kill -9 {pid}")
                if done.returncode == 0:
                    ended.append((seconds(age), seconds(cpu), why, args))
        if ended:
            hours = sum(cpu for _, cpu, _, _ in ended) / 3600
            folder = re.search(r"/([^/]+)/target", ended[0][3])
            text = (f"{name}: ended {len(ended)} forgotten test program(s), oldest {max(a for a, *_ in ended) // 3600} h, "
                    f"{hours:.1f} processor hours burned; first from {folder[1] if folder else ended[0][3][:60]} ({ended[0][2]})")
            print(text)
            OFFICE.mkdir(parents=True, exist_ok=True)
            with (OFFICE / "alerts.log").open("a") as log:
                log.write(time.strftime("%Y-%m-%d %H:%M") + " stale-procs " + text + "\n")
    print("stale-procs: " + (f"{bad} found" if bad else "nothing stale"))


if __name__ == "__main__":
    main()
