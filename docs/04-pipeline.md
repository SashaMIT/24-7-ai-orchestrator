# 04 · Pipeline

Every change goes through the same six gates. No single AI both writes and approves its own work, and no review replaces a real test run.

## The six gates

```mermaid
flowchart TD
    S["1. Spec<br/>orchestrator writes what, why, proof, size limit"] --> B["2. Build<br/>one AI family, own worktree, commits locally"]
    B --> C{"Compiles at the<br/>committed head?"}
    C -- no --> B
    C -- yes --> R1["3a. Review<br/>family B"]
    C -- yes --> R2["3b. Review<br/>family C"]
    R1 --> G{"4. Any High, or any Medium<br/>in changed lines?"}
    R2 --> G
    G -- yes --> F["Fix round<br/>spec lists every finding"] --> B
    G -- no --> T1["5a. Full suite<br/>Mac, exact commit"]
    G -- no --> T2["5b. Full suite<br/>Linux, exact commit"]
    T1 --> M{"Both receipts green<br/>at the same commit?"}
    T2 --> M
    M -- no --> F
    M -- yes --> P["6. Pull request<br/>green CI, merge queue<br/>tested against latest main"]
    P --> D["Merged"]
```

| Gate | Who | What it catches |
|---|---|---|
| **1. Spec** | Orchestrator | A vague job. Every spec says what, why, how to prove it, and the size limit. Template: [spec-template.md](../templates/spec-template.md) |
| **2. Build** | One builder family | Writes the change in its own worktree and commits locally. Never pushes |
| **3. Two reviews** | Two other families | Logic, security, missed callers, weak tests. Prompt: [review-prompt.md](../templates/review-prompt.md) |
| **4. Fix rounds** | Builder, then reviews again | Repeat until no High and no Medium in changed lines |
| **5. Full test suite** | Mac and Linux test machines | Anything that breaks elsewhere in the code, or only on one platform |
| **6. Pull request** | GitHub CI and merge queue | The final automatic proof, run against the latest main |

The fix loop is normal. Most changes need one or two fix rounds.

### Small checks between the gates

- **Compile check at the committed head** before any review starts. Builders sometimes report "all green" on a head that does not compile. [scripts/on-round-done.sh](../scripts/on-round-done.sh) does this check first.
- **Read the builder's "not proven" section** before starting reviews. A builder that lists something it broke has not finished.
- **Read the non-test diff of every round** yourself (the orchestrator does). Builders under pressure to pass a rule sometimes find a way around it instead.

## The merge rule

A change merges only when all of these are true:

1. Two reviews from two families other than the builder's, both on the **final** round.
2. No High anywhere, and no Medium in the lines this change touches.
3. A full test-suite receipt on a Mac **and** on Linux, both at the exact commit being merged.
4. Green CI on the pull request.
5. The merge queue tested it against the latest main and passed.

Notes on the rule:

- **Lows do not block.** A HOLD that lists only Lows meets the rule. Fix them in the next change or note them.
- **A Medium in untouched code** (not a security issue) does not block. It becomes a tracked follow-up. Highs and Mediums in changed lines always block.
- **Changes with no product code** (tests, docs, scripts) can use a lighter rule: one independent review plus green CI. Write that into your standing brief if you want it.
- **The orchestrator may merge by itself** only when every point holds, and only if your standing brief says so.

## The size rule

Keep each change to about **250 lines of product code** (tests and docs not counted).

Why: a big change goes round in circles. Each review reads the whole growing branch, finds new faults in lines that had not changed, and the fix round adds more lines with more faults. In one bad week the owner's lab ran about 110 builds and closed few goals, because branches had grown past their limits and too many lanes ran at once. Small changes usually pass in one or two rounds.

Rules that go with it:

- **At most about four lanes of work at once.** Finish few tracks rather than start many.
- **Count lines the normal way.** A builder once squeezed under a line limit by packing logic and turning off the formatter. The spec now forbids that.
- **When a fix needs a new moving part** (a background task, a restart, a watcher), first ask whether a simpler static rule removes the need. A new moving part in a fix round usually costs another round.

## How to split a big change

Split by what can merge on its own and leave main working:

| Pattern | Example |
|---|---|
| **Plumbing first, behaviour second** | Piece 1 adds the new type and its tests, unused. Piece 2 wires it in |
| **One caller at a time** | Piece 1 moves one caller to the new path. Pieces 2 to 4 move the rest |
| **Off by default** | Piece 1 adds the feature behind a switch that is off. Piece 2 turns it on with tests |
| **Read path, then write path** | Piece 1 reads the new format. Piece 2 writes it |
| **Refactor, then change** | Piece 1 is a pure move with no behaviour change. Piece 2 is the small real change, easy to review |

Each piece gets its own spec, its own reviews and its own receipts.

## Stacked pieces

When piece 2 needs piece 1 before piece 1 has merged, stack it: build piece 2 on piece 1's branch.

```mermaid
flowchart LR
    main["main"] --> p1["piece 1<br/>PR open"] --> p2["piece 2<br/>built on piece 1"] --> p3["piece 3<br/>built on piece 2"]
```

Rules for stacks:

- **Stack on the newest head.** If piece 1 gets a fix round, merge piece 1's new head into piece 2 before building piece 2's next round. A stack built on an old head re-creates bugs the base already fixed.
- **Refresh from the bottom, in order.** Merge piece 1 into 2, then 2 into 3.
- **Check open pull requests before writing a spec.** A plan written from main alone cannot see work already in flight. Before assigning a piece, list the open PRs for the same goal and stack on them, or you build the same thing twice.
- **Trial-merge lanes that are close to merging** before the first one lands, so you see conflicts early.
- **A merge of main into a branch that resolves conflicts needs its own review.** A non-builder family reads the merge (`git show --remerge-diff`) before it goes forward.

## Receipts at the exact head

A receipt is a full test-suite run at one exact commit, saved with that commit's hash, the host, the pass and fail counts, the exit code and the time. [scripts/receipt-remote.sh](../scripts/receipt-remote.sh) makes one.

Why exact: a receipt for an older commit proves nothing about the new one. One commit of difference is enough to break a test.

Rules:

- **Commit first, then run the receipt.** A receipt of a working folder with uncommitted changes is not a receipt of anything.
- **Run the full suite, never a name filter.** Filters miss tests in other modules that read the files you changed. In the owner's lab two reviewers passed a change whose full-suite run then found two failing tests.
- **Check the count is the size you expect.** A suite that "passed" in a fraction of its usual time may have run zero tests because the disk was full or a step was cut off. The receipt script marks a run with too few results as INCOMPLETE.
- **Read the exit code of every step,** not just the test counts. A suite can pass while its lint step failed.
- **Mac and Linux at the same commit.** Some bugs live on one platform only. A platform port that compiles cleanly can still fail many tests when actually run there.
- **One suite per machine at a time.** Overlapping suites cause false failures. A failure from an overlapping run is unproven until a solo rerun.

## Testing against the latest main

A pull request's CI tests the PR **merged with the current main**, not the branch alone. Main keeps moving, so a branch that was green yesterday can fail today.

- **Use a merge queue.** It tests each PR against the latest main, plus anything ahead of it in the queue, before it lands.
- **Before the final receipt, merge current main into the branch.** Especially after any merge that added a test which checks the whole codebase.
- **After each merge, check main's own CI.** Two PRs can each pass alone and break main together. If main goes red, every PR after it inherits the failure. When a PR fails a test it does not touch, check main first before calling it flaky.
- **Hold other pushes while a PR sits in the merge queue.** Each push starts a CI run that competes for the same runners.
- **A cancelled check is not a pass.** Treat a check GitHub cancelled (for example, at its time limit) as a failure until a rerun says otherwise.

Next: [05 · Operations](05-operations.md)
