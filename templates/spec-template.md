# Spec: [name]-r[round]

<!--
TEMPLATE for a builder job. A builder does what the spec says, not what you meant, and it
sees nothing but this file, so every requirement and limit must be written here. Keep it
short, because a builder follows a short spec better. The orchestrator fills it in.
No secrets, private paths or customer data.
-->

**FIRST LINE OF WORK:** create `.build-report.md` at the top of your worktree now with the title line, and append to it as you finish each item. It is git-ignored, so never commit it; run-build.sh moves it to the office logs. Do not stop after announcing a step. Your last printed line, and the report's last line, must be `BUILD: DONE` or `BUILD: BLOCKED (reason)`.

## Goal

[One or two sentences: what changes for the user or the system.]

## Why

[Why this matters now, in plain words. What it unlocks.]

## Base

- Worktree: [path], branch [name], based on [main / the newest head of PR #N if stacked].
- Open pull requests that touch the same area: [list, or "none"]. Reuse their helpers: [names].

## Scope

- Change: [files or modules]
- Do not change: [files, public interfaces, safety checks, red-team tests]
- **Size limit:** about [250] lines of product code, counted with normal formatting. No formatter skips to fit. Tests and docs do not count.

## Rules

- Commit each finished item locally. If your sandbox cannot commit, say so in the report and leave the work in place; the orchestrator commits for you. Never push, never merge, never force anything.
- No new dependencies, features or config switches unless listed here.
- Any new path that reaches an existing check reuses that check; never a new or partial copy of it.
- If you delete or rename anything, search the whole repo for its name (all languages, including files that embed it) and list every hit in the report.
- If you change an existing test's expected result, stop and say so in the report. Do not continue.
- Do not wait for other folders' jobs. Run your own commands only.

## Proof

1. Tests to add: [what each test shows]. Each new test must **fail without the change**; show that.
2. Commands to run at your committed head, with their output in the report:
   - [build / compile check]
   - [lint with all targets, warnings as errors]
   - [the whole module or crate you edited, not a name filter]
   - [any CI script that checks source text]
3. Run new tests by exact name and give the count.

## Report

Before you report, work through the builder pre-flight checklist that run-build.sh appends below this spec, and say which items you checked. (It is pasted in because a builder inside its worktree cannot read the office folder.)

The report (`.build-report.md`) ends with these sections, in this order:

1. **What changed:** files and a one-line reason each.
2. **Proof:** each command, its result and counts.
3. **Not proven:** anything you could not run or check, and why. If you broke a caller, say BLOCKED.
4. **Size:** product lines added and removed.
5. Last line: `BUILD: DONE` or `BUILD: BLOCKED (reason)`. Print the same line as the last line of your output.

<!-- For a fix round, add: -->
## Findings to fix (round [n])

| # | Severity | Finding | Where |
|---|---|---|---|
| 1 | [High/Medium] | [the reviewer's finding, checked against the code by the orchestrator] | [file:line] |

Fix every finding above, nothing else. For each, say in the report how the fix removes the cause.
