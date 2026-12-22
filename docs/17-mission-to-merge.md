# 17 · From mission to merge

A lab full of busy workers can still build the wrong thing, or build the right thing and never be able to prove it is done. The thread that prevents both runs from the owner's mission down to each merged change and back up to a counted, graded result. This page follows that thread end to end, the way the owner's lab runs it.

```mermaid
flowchart TD
    M["Mission<br/>vision and principles"] --> R["Roadmap<br/>milestones"]
    R --> C["Checks<br/>exact, testable wording"]
    C --> S["Scoping<br/>census, design if unclear"]
    S --> L["Slices<br/>about 250 product lines, stacked"]
    L --> P["Spec per slice"]
    P --> B["Build, reviews, fix rounds,<br/>test runs, PR, CI, merge queue"]
    B --> G["Booking grade<br/>evidence vs exact wording"]
    G --> N["Counters move<br/>overall, real-product, release-blocking"]
```

## 1. Mission to milestones to checks

A goal like "make it secure" can never be finished, because nobody can say when it is true. So the owner's vision and principles are written down in a principles file, then mapped into a roadmap of milestones. Each milestone is a list of checks, and each check has an exact, testable wording: a statement that is either proven true by evidence or not.

> **Your choice:** how fine to cut checks. Smaller checks close more often and show progress sooner; larger ones are fewer to track but can sit open for weeks. A good check can be proven by one clear piece of evidence.

## 2. Progress is counted in checks, not merges

Merges feel like progress, but a merged change that does not fully prove a check has not moved the goal. So a check is "booked" only after a separate grader agent reviews the evidence against the check's exact wording, and agrees it is proven.

The owner sees three numbers, because each answers a different question:

- **overall:** checks booked out of the total;
- **real-product:** checks proven on the real product path, not only in a test harness;
- **release-blocking:** checks that block the next release and are still open.

They appear on live dashboard pages that the orchestrator keeps current (see [15 · Virtual Office](15-virtual-office.md)). Two templates make this concrete: [templates/checks-ledger.md](../templates/checks-ledger.md) for the checks and their counters, and [templates/grader-prompt.md](../templates/grader-prompt.md) for the grader that books them. The grader runs like any reviewer, through `bash scripts/run-review.sh <family>:<kind> <check-id> <brief> --grade`, from a family that neither built nor reviewed the work; its ended line reads `GRADE ... BOOK` or `DO-NOT-BOOK (...)`.

For everything a person does with the product, the evidence is a run on the installed product, on every system, at one commit on main. [scripts/goals-table.py](../scripts/goals-table.py) puts those runs into one table and refuses the ones that prove nothing. Read [22 · From busy to done](22-from-busy-to-done.md) before you cut your first check into slices: slices alone gave us many merges and no finished goal.

## 3. Turning a check into tasks

Each check first gets **one owner**, who stays with it until it is proven ([templates/owner-brief.md](../templates/owner-brief.md)). The slices below are parts of the owner's work, not separate jobs that nobody joins.

A check is usually too big to build in one go, and building before understanding what already exists leads to duplicate or misplaced work. So Claude first scopes it:

- **What exists and what is missing,** from a census of the code: where the relevant paths are, what tests already cover them, and what the check's wording still needs.
- **A design from a local model** ([DeepSeek](https://huggingface.co/deepseek-ai)) when the shape is unclear, so the orchestrator has a second opinion before committing builders to a direction.
- **Slices of about 250 product lines,** stacked when they depend on each other, so each one can be reviewed in full and merged on its own (see [04 · Pipeline](04-pipeline.md)).

## 4. A written spec for each slice

A builder does what the spec says, not what you meant. A vague spec buys a round of review just to discover what was wanted. So each slice gets a written spec ([templates/spec-template.md](../templates/spec-template.md)) that says:

- what to change, and why;
- how to prove it;
- the rows (tests) that must go red without the change, so the tests prove the change and not just themselves;
- the size limit;
- the forbidden things (files, interfaces, shortcuts);
- "end with BUILD: DONE or BUILD: BLOCKED", so scripts can tell how it ended.

## 5. Through the gates

From there each slice follows the same path, and each step exists because skipping it once let something broken through:

**build → reviews → fix rounds → test runs → pull request → CI → merge queue → booking grade.**

The details are in [04 · Pipeline](04-pipeline.md) (gates and merge rule) and [19 · GitHub CI](19-github-ci.md) (CI and the merge queue). The booking grade comes last, because only a merged, tested change can count toward a check.

## 6. Tracking

An orchestrator that loses track of a pending decision or a known fault will either repeat work or forget it. A few plain files in `~/office` keep the state visible, to the orchestrator and to a fresh session after a restart (templates in [templates/](../templates/)):

| File | What it holds | Why |
|---|---|---|
| Alert log | One line per job end | Wakes the orchestrator and records what happened |
| `STATE.md` | Running jobs, open PRs and stacks, quota this week, the alert pointer | A compacted or fresh session knows what is in flight |
| `STATE.md`, section "Follow-ups" | Faults found in code a change did not touch | They are tracked without blocking the change that found them |
| `NEXT-UP.md` | Decisions waiting on the owner, standing permissions, the next jobs in order | Nothing waiting is forgotten between sessions |
| `LESSONS.md` | Every mistake and the rule it taught | The same mistake does not happen twice |

## Who writes what

Clear ownership avoids two workers doing the same job and stops any one worker approving its own. The delegation matrix is in [01 · Concepts](01-concepts.md#who-writes-what). Its rule: the designer of a fix never reviews it, and a builder's family never reviews its own work.

Next: [18 · Network](18-network.md)
