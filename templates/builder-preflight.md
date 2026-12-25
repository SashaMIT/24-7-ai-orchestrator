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

## The moment you know a cause

**Write it down before you repair it.** Three sentences in the findings note that your brief names: what a user meets, the cause, and whether it is proven or likely. The lab reads that note while you go on. Somebody else may be looking for the same cause right now.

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

## Added from one day of review holds

In one day reviewers held 42 rounds with 114 serious findings, and they fell into ten kinds. Items 11 to 18 are those kinds as checks. Replace them with your own lab's kinds: sort a day's findings, write one line per kind, and re-measure the pass rate.

11. **Name the test that guards each safeguard.** For every new refusal, guard, limit or wiring line, write beside it (in the report) the test that fails if that line is deleted. If there is none, add one that triggers it and asserts the exact message or error code.
12. **Check what happened before each early exit.** For every new early return, error branch, stop path and lock path: what was already written, registered or unlocked? A stop must end as "stopped", not "failed"; a failed lock must still lock; nothing is saved before the check that could reject it.
13. **Write down nested deadlines and lock order.** If the change nests two timeouts or takes two locks, state both deadline values and the lock order in a comment, make the inner deadline shorter than the outer, and do no slow work while holding a lock the caller also holds.
14. **Give every new buffer, queue, loop, retry and child process a stated limit,** with a test at limit plus one that expects a plain refusal. On timeout, stop the whole process group, not just the parent.
15. **Run the changed path once on the real thing** (the installed product, the real service, the release build, the target machine), not only a mock, and paste the output. Timing evidence must come from the final commit.
16. **Test matchers against awkward input:** upper and mixed case, plurals, empty values, `.` and `..` path segments, query and fragment characters, symlinks. On any parse or clock error, refuse.
17. **Test that valid input still passes.** For every new validation or redaction rule, add rows of ordinary valid input that must come through unchanged, including the old shape of any file you added a field to.
18. **Read each new message once as a user.** It names the true cause, and two different problems do not produce the same sentence.
