# Builder pre-flight checklist

<!--
TEMPLATE. Repeated fix rounds in the owner's lab traced back to the same few causes: missed
callers, tests checked against the wrong shape, tests that could not fail, stale counts,
overlap with sibling branches. Catching those before review saves a whole round each time.
run-build.sh appends this checklist to every spec, because a builder inside its worktree
cannot read the office folder. Adapt the commands to your toolchain.
-->

Work through every item before you write `BUILD: DONE`. In your report, list each item with "checked", "not applicable" or "could not check (why)".

## Requirements

1. **Read the governing requirements** (the spec and anything it cites) and map each one to a production path and a test row that proves it.

## Callers and data flow

2. **Trace every producer, caller and consumer** of what you changed, including first use and reuse (a value created once and read again later).
3. **Check test inputs and outputs against the real implementation,** not against what you expect it to do.
4. **Keep expected values independent of the code under test.** A test that computes its expected value with the same function it tests proves nothing.
5. **Pin every form and file covered by an "only one source" rule,** so a second copy cannot appear unnoticed.

## Outcomes

6. **Test every outcome:** success, refusal, failure, timeout, cancellation and drop (the caller goes away mid-way).

## Plants (proof that a test can fail)

7. **For each plant:** start from a green baseline; make one production edit that breaks the rule; confirm the named assertion goes red; restore the code and confirm green again.

## Running the tests

8. **Require a nonzero selected-test count.** A filter that matches nothing "passes". Run target-OS rows and plants on the platform they target.

## At the final commit

9. **Run format and all-target, warnings-as-errors checks** at the commit you will report, and record that head and a clean working state (`git status` empty; the git-ignored `.build-report.md` does not count).

## Size and overlap

10. **Check the slice size** against the spec's limit, check overlap with sibling branches (other open pieces of the same goal), then update the size, counts and claims in `.build-report.md` so they match the code. (The orchestrator writes the PR description from them; builders never touch GitHub.)
