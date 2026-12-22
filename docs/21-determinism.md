# 21 Push judgment into determinism

Reviews by other AI families are the most expensive check in the lab, and the least predictable. Every time a reviewer catches something a tool could have caught, you paid for judgment where a rule would do, and the next round can miss it again. The aim: **tools decide everything they can; reviewers spend their judgment only on what no tool can decide.**

A good order of preference, cheapest and most certain first:

1. **Shape of the code:** types that make illegal states impossible, clear module boundaries, dead code deleted so agents cannot copy the wrong pattern.
2. **Static checks:** formatter, linter, type checker, import-boundary and dependency rules.
3. **Tests on examples:** integration and end-to-end tests, golden files, property tests and fuzzing, differential tests (two implementations or two platforms must agree), mutation testing (would the tests catch a planted bug?).
4. **Proofs on all inputs:** model checking or a solver, only for the few parts where it pays.
5. **Runtime checks:** assertions and invariants, deterministic simulation, tracing.
6. **The loop that runs them:** CI gates, reproducible builds, sandboxes, fast tests.
7. **Agent judgment:** rules, skills, prompts and review, last, for what nothing above can decide.

## What we added after measuring our own lab

### 1. Two guards that run before any reviewer

`scripts/test-strength-guard.sh` runs on the builder's change before the push:

- **Net-removed assertions.** In test and CI-policy files, if the change removes more assertion lines than it adds, the round stops for a person to look. Deleting what a test checked is the most common way an agent turns a red test green. A real reviewer caught this for us once; now no reviewer has to.
- **Formatting in every touched workspace.** Our runner formatted and checked the main workspace only, so example projects with their own workspace failed formatting at review twice in one night. The guard finds the workspace of every touched Rust file and runs `cargo fmt --check` there.

Both are plain shell and decide the same way every time.

### 2. Measure your own rules

We had a rule since early in the month: before every non-trivial build, a reviewer writes a checklist into the task (a "pre-plan"), so the builder meets the bar the first time. It sounded obviously good. We measured it with `scripts/measure-rule.py` over about 350 rounds:

| | Rounds | First review all PASS |
|---|---|---|
| With the pre-plan | 202 | 42% |
| Without it | 140 | 41% |

No measurable difference. Slices differ in difficulty, so this is "no evidence either way", not proof the rule is useless, but it also cost time: one night it held the main builder idle for twenty minutes waiting for its turn. The lesson is the method: **any rule that costs time or tokens gets measured, and a rule with no measurable effect gets a head-to-head trial before it stays.**

### 3. Turn repeated findings into checks

`scripts/repeat-findings.py "<reviews glob>" 7 4` reads a week of review reports and lists word pairs that recur across different reports. Ours showed, among others:

- stale doc comments ("comment says", "doc comment"): about 20 reports
- tests that stay green when the code under test is deleted ("deleting leaves"): 10 reports
- builds that break only on an unsupported OS ("unsupported unix", "windows builds"): about 12 reports
- claims in commit messages with no proof ("unproved claim"): 7 reports

Each one is a candidate for a tool: a cross-platform compile check in the runner, automated mutation testing, a claim-to-evidence check. Run it weekly; when a pair passes the threshold, build the check and add it to the runner instead of another reminder in a prompt.

### 4. Plant bugs automatically, not only by hand

We already "show the test red": the builder plants the bug a test is meant to catch and proves the test fails. That is mutation testing done by hand, on the cases the builder thinks of. Automated mutation testing (for Rust, `cargo-mutants`) and fuzzing of parsers (`cargo-fuzz`) find the cases nobody thought of. Both are new downloads, so in our lab they wait for the owner's yes, like every new package.

## How to adopt it

1. Add `test-strength-guard.sh` to your build runner, after the build and before the push. Treat any output as a stop.
2. Run `measure-rule.py` on your alert log for every rule that costs time. Keep the result in your lessons file.
3. Run `repeat-findings.py` weekly. Every pair above your threshold gets an owner and a tool, or a written reason why no tool can decide it.

Next: [22 · From busy to done](22-from-busy-to-done.md)
