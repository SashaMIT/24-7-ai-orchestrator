#!/usr/bin/env python3
"""goals-table.py: one honest table of what the installed product really does.

    python3 scripts/goals-table.py --repo <clone> --goals goals.json --results <folder> [--state closed.json]
    python3 scripts/goals-table.py --repo ~/code/YOUR_REPO --goals goals.json --results results/

Problem it solves: a lab can merge thousands of tested pieces and finish no goal,
because nobody asks the installed product (docs/22). Every acceptance test writes one
small result file per goal and system. This reads them all and prints, per goal and
system, one of four answers:

    PASS            the installed product did it, in front of the test
    FAIL            it was tried and did not work
    NOT CONNECTED   the parts exist, but no person can reach them
    NO RESULT       no run, or a result that cannot be believed (the reason is printed)

A goal is closed only when, at ONE commit,
  1. every system it needs says PASS,
  2. that commit is on the main branch,
  3. the test that ran is the one in that commit, and main still has the same one
     (an old, easier test must not close a goal),
  4. no result contradicts itself: a PASS with a fact that was wrong, not seen or
     missing is NO RESULT.
Two results for the same goal, system and commit: the worst one counts. A second try
does not turn a FAIL into a PASS; a fix does, and a fix is a new commit.
A newer commit on main that says FAIL or NOT CONNECTED opens a closed goal again. A
newer commit without results does not.

THE GOALS FILE (example: templates/goals.json)
    main      branch to compare with, for example "origin/main" (fetch it first)
    systems   the systems every goal must work on
    goals     a list of: id, title, test_file (path in the repository) and, only if
              this goal differs, its own systems

A RESULT FILE (example: templates/goal-result.json), any name ending in .json
    goal, system   as in the goals file
    commit         full id of the commit the installed program was built from
    test_file      path of the test in the repository
    test_blob      `git hash-object <test file>`, run on the file that really ran
    result         PASS, FAIL, NOT CONNECTED or NO RESULT
    facts_expected how many facts the test has to see
    facts          a list of: name, answer ("right", "wrong" or "not seen"), note
    reason         one sentence; needed for everything but PASS
    finished       when, for people; it decides nothing

--state remembers which goals were closed. If one is not closed any more, a REOPENED
line comes first and the exit code is 3: the most important message this can send.
Exit code: 0 the table was made, 2 it could not be made, 3 a goal was reopened.
Tests: python3 -m unittest discover -s scripts/tests
"""
import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

WORST_FIRST = ["FAIL", "NOT CONNECTED", "NO RESULT", "PASS"]
FACT_ANSWERS = ("right", "wrong", "not seen")


class CannotMakeTable(Exception):
    pass


def git(repo, *args):
    p = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True)
    return p.stdout.strip() if p.returncode == 0 else None


def load_goals(path):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        goals = data["goals"]
        main, systems = data["main"], data["systems"]
        seen = set()
        for g in goals:
            g.setdefault("systems", systems)
            if not (g["id"] and g["title"] and g["test_file"] and g["systems"]):
                raise ValueError(f"goal {g['id']!r} has an empty field")
            if g["id"] in seen:
                raise ValueError(f"goal {g['id']!r} is there twice")
            seen.add(g["id"])
        if not goals or main.startswith("-"):
            raise ValueError("no goals, or a bad name for main")
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as e:
        raise CannotMakeTable(f"cannot use the goals file {path}: {type(e).__name__}: {e}")
    return main, goals


def why_not_believed(r):
    """The first thing that makes a result contradict itself, or None."""
    facts, expected = r.get("facts"), r.get("facts_expected")
    if r["result"] != "PASS":
        return None if r.get("reason") else "gives no reason"
    if not isinstance(facts, list) or not facts or type(expected) is not int:
        return "says PASS without a list of facts and facts_expected"
    for f in facts:
        if not isinstance(f, dict) or f.get("answer") not in FACT_ANSWERS:
            return "has a fact without a clear answer"
        if f["answer"] != "right":
            return f"says PASS, but \"{f.get('name', '?')}\" was {f['answer']}"
    if len(facts) != expected:
        return f"says PASS with {len(facts)} of {expected} facts"
    return None


class Table:
    def __init__(self, repo, main, goals):
        self.repo, self.main, self.goals = repo, main, {g["id"]: g for g in goals}
        commits = git(repo, "rev-list", "--topo-order", main, "--")
        if not commits:
            raise CannotMakeTable(f"cannot read {main} in {repo} (is it a clone, and is the branch fetched?)")
        self.age = {c: i for i, c in enumerate(commits.split("\n"))}   # 0 = newest on main
        self.found = {gid: {} for gid in self.goals}                   # goal -> commit -> system -> [(answer, note)]
        self.notes = []

    def add_file(self, path):
        try:
            r = json.loads(Path(path).read_text(encoding="utf-8"))
            goal, system, commit, result = r["goal"], r["system"], r["commit"], r["result"]
            if result not in WORST_FIRST:
                raise ValueError(f"unknown result {result!r}")
            g = self.goals.get(goal)
            if g is None or system not in g["systems"]:
                raise ValueError(f"goal {goal!r} on {system!r} is not in the goals file")
            if not re.fullmatch(r"[0-9a-f]{40}([0-9a-f]{24})?", commit):
                raise ValueError("commit is not a full commit id")
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as e:
            self.notes.append(f"{Path(path).name}: not counted: {type(e).__name__}: {e}")
            return
        doubt = self.wrong_test(g, r) or why_not_believed(r)
        # Doubt takes a PASS away. It never hides a FAIL.
        answer = "NO RESULT" if doubt and result == "PASS" else result
        self.found[goal].setdefault(commit, {}).setdefault(system, []).append(answer)
        where = f"{goal} on {system} at {commit[:9]}"
        if doubt:
            self.notes.append(f"{where}: {result} {'not counted' if answer != result else 'counted'}: {doubt}")
        elif result != "PASS":
            self.notes.append(f"{where}: {result}: {r['reason']}")

    def wrong_test(self, goal, r):
        path = goal["test_file"]
        if r.get("test_file") != path:
            return "ran another test than the goals file names"
        there = git(self.repo, "rev-parse", "--verify", "--quiet", f"{r['commit']}:{path}")
        if there is None:
            return "the commit or its test file is not in this repository"
        if r.get("test_blob") != there:
            return "the test that ran is not the one in that commit"
        if git(self.repo, "rev-parse", "--verify", "--quiet", f"{self.main}:{path}") != there:
            return "main has another version of this test today"
        return None

    def answers(self, gid, commit):
        """One answer per needed system at this commit; of several, the worst."""
        got = self.found[gid].get(commit, {})
        return {s: min(got.get(s, ["NO RESULT"]), key=WORST_FIRST.index) for s in self.goals[gid]["systems"]}

    def row(self, gid):
        """(commit to show, its answers, closed?, why not)"""
        tested = self.found[gid]
        on_main = sorted((c for c in tested if c in self.age), key=self.age.get)
        for c in on_main:   # newest first; the first commit that settles the question decides
            a = self.answers(gid, c)
            if set(a.values()) == {"PASS"}:
                return c, a, True, ""
            if "FAIL" in a.values() or "NOT CONNECTED" in a.values():
                break
        else:
            c = on_main[0] if on_main else None
        if c is None:       # nothing on main yet: show a branch, which cannot close anything
            if not tested:
                return None, self.answers(gid, ""), False, "no run yet"
            c = min(tested, key=lambda x: ([v != "PASS" for v in self.answers(gid, x).values()].count(True), x))
            return c, self.answers(gid, c), False, "this commit is not on main"
        a = self.answers(gid, c)
        return c, a, False, "; ".join(f"{s}: {v}" for s, v in a.items() if v != "PASS")


def render(table, systems):
    lines = ["| Goal | " + " | ".join(systems) + " | Commit | Closed |", "|---" * (len(systems) + 3) + "|"]
    closed = []
    for gid, g in table.goals.items():
        c, answers, done, why = table.row(gid)
        if done:
            closed.append(gid)
        cells = [g["title"].replace("|", "/")] + [answers.get(s, "not needed") for s in systems]
        lines.append("| " + " | ".join(cells + [c[:9] if c else "none", "**yes**" if done else f"no ({why})"]) + " |")
    return lines, closed


def reopened(state_file, closed):
    """Which goals were closed last time and are not now? Then remember this time."""
    path = Path(state_file)
    try:
        before = json.loads(path.read_text(encoding="utf-8"))["closed"] if path.exists() else []
        lost = [g for g in before if g not in closed]
        tmp = path.with_name(path.name + ".new")
        tmp.write_text(json.dumps({"closed": closed}, indent=2) + "\n", encoding="utf-8")
        os.replace(tmp, path)
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise CannotMakeTable(f"cannot use the state file {state_file}: {e}")
    return lost


def main(argv=None):
    p = argparse.ArgumentParser(description="One table of what the installed product really does.")
    p.add_argument("--repo", required=True, help="a clone that has main and the tested commits")
    p.add_argument("--goals", required=True)
    p.add_argument("--results", required=True, help="folder with result files; subfolders are read too")
    p.add_argument("--state", help="remembers closed goals, to report one that is not closed any more")
    a = p.parse_args(argv)
    try:
        branch, goals = load_goals(a.goals)
        if not Path(a.results).is_dir():
            raise CannotMakeTable(f"no results folder {a.results}")
        table = Table(a.repo, branch, goals)
        for f in sorted(Path(a.results).rglob("*.json")):
            table.add_file(f)
        systems = list(dict.fromkeys(s for g in goals for s in g["systems"]))
        lines, closed = render(table, systems)
        lost = reopened(a.state, closed) if a.state else []
    except CannotMakeTable as e:
        print(f"goals-table: {e}", file=sys.stderr)
        return 2
    for gid in lost:
        print(f"REOPENED: {table.goals[gid]['title'] if gid in table.goals else gid + ' (no longer in the goals file)'}")
    print(f"{len(closed)} of {len(goals)} goals closed ({branch} is at {next(iter(table.age))[:9]})\n")
    print("\n".join(lines))
    if table.notes:
        print("\nNotes:")
        print("\n".join(f"- {n}" for n in table.notes))
    return 3 if lost else 0


if __name__ == "__main__":
    sys.exit(main())
