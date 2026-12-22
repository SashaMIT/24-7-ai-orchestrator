# 04 · Pipeline

An AI that writes code will also tell you the code is fine, and it is often wrong. The pipeline exists so that no single AI both writes and approves its own work, and so that no review, however confident, replaces a real test run. Every change goes through the same six gates.

## The six gates

Each gate catches a kind of failure the others miss, so the order matters: cheap checks run first, expensive ones only on work that survived them. The flow:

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

What each gate is for, and who runs it in the owner's lab:

| Gate | Who | What it catches |
|---|---|---|
| **1. Spec** | Orchestrator (Claude) | A vague job. Every spec says what, why, how to prove it, and the size limit. Template: [spec-template.md](../templates/spec-template.md) |
| **2. Build** | The builder slot: [Grok](https://x.ai) via [Cursor](https://cursor.com/cli)'s agent CLI, Codex, or a local model such as [DeepSeek](https://huggingface.co/deepseek-ai) on the Sparks or GLM on the Mac Studios | Writes the change in its own worktree and commits locally. Never pushes |
| **3. Two reviews** | Two reviewer slots from families other than the builder's: Gemini, Codex (read-only), DeepSeek or GLM | Logic, security, missed callers, weak tests. Prompt: [review-prompt.md](../templates/review-prompt.md) |
| **4. Fix rounds** | Builder, then reviews again | Repeat until no High and no Medium in changed lines. From the third review on, a [written rule](22-from-busy-to-done.md#4-reviews-that-end) says what must be fixed and what goes on a list |
| **5. Full test suite** | Mac Studios and the Linux box | Anything that breaks elsewhere in the code, or only on one platform |
| **6. Pull request** | GitHub CI and merge queue | The final automatic proof, run against the latest main |

The fix loop is normal. Most changes need one or two fix rounds.

### When test runs start: alongside the reviews, or after them

The diagram draws the full test suite after the reviews, because that is the rule that matters: a change needs both clean reviews and green receipts at the same commit. When the receipts actually start is a choice about scarce machines. When test hosts are free, start them alongside the reviews: [scripts/on-round-done.sh](../scripts/on-round-done.sh) does that by default, and the example day in [13 · A day in the life](13-day-in-the-life.md) runs that way. When test hosts are scarce, start them only after both reviews pass (`--receipts later`), so a change that needs a fix round does not spend an hour of test time first. Either way, a new round means new receipts at the new commit.

### Small checks between the gates

Before a builder starts, a strong reviewer from a different family runs a design pre-flight ([scripts/design-preflight.sh](../scripts/design-preflight.sh)): it reads the task and the code and writes the best implementation into the spec, so the builder implements a checked design instead of improvising one. The reviewer who will judge the round writes it, and ends with the failure cases it will check, so the builder aims at the review bar from the start. [scripts/run-build.sh](../scripts/run-build.sh) refuses a spec without it, so it cannot be forgotten.

A reviewer's time is wasted on code that does not compile, and a builder's summary is not evidence. Builders work through [templates/builder-preflight.md](../templates/builder-preflight.md) before they report, which catches most of what reviewers would otherwise find. Then four small checks keep the expensive gates honest:

- **A compile check at the committed head** before any review starts, because builders sometimes report "all green" on a head that does not compile. [scripts/on-round-done.sh](../scripts/on-round-done.sh) does this first.
- **Reading the builder's "not proven" section** before starting reviews, because a builder that lists something it broke has not finished.
- **The orchestrator reading the non-test diff of every round,** because builders under pressure to pass a rule sometimes find a way around it instead.
- **A look at every removed line,** because one builder deleted code it should not have touched. [scripts/run-build.sh](../scripts/run-build.sh) reports the count as `removed=` in its ended line.

## The merge rule

<p align="center"><img src="../images/merge-rule.svg" alt="The five conditions required before any code change merges into main, plus the rules for Lows, late Highs in the queue, and non-product changes." width="760"></p>

A merge is the one step that is hard to take back, and it lands on everyone else's work. So a change merges only when all of these are true:

1. Two reviews from two families other than the builder's, both on the **final** round.
2. No High anywhere, and no Medium in the lines this change touches. One exception, from the third review on: a Medium that is not about keys, sign-in, permissions, other people's data, data loss, a false claim or a CI failure, and is not small to fix, may be named under "Limits" and put on the follow-up list. The orchestrator decides that in writing, in the brief, and both reviewers must still pass the change.
3. A full test-suite receipt on a Mac **and** on Linux, both at the exact commit being merged.
4. Green CI on the pull request.
5. The merge queue tested it against the latest main and passed.

A rule that blocks on every small note stalls the lab, so the owner's rule has deliberate limits:

- **Lows do not block.** A HOLD that lists only Lows meets the rule. Fix them in the next change or note them.
- **A Medium in untouched code** (not a security issue) does not block. It becomes a tracked follow-up. Highs, and Mediums in changed lines, always block.
- **The orchestrator may merge by itself** only when every point holds, and only if your standing brief says so.
- **A queued pull request is not merged yet.** If a late review finds a High in a change already in the merge queue, pull it from the queue and treat the High exactly like one in review.

> **Your choice:** changes with no code that runs in the product (tests, docs, scripts) can use a lighter rule: one reviewer plus green CI. That saves review quota without lowering the bar where it matters, because product code keeps two reviewer families and full test runs. The owner uses it. If you prefer to approve every merge yourself, say so in the standing brief and the orchestrator will ask.

## The size rule

Big changes go round in circles. Each review reads the whole growing branch and finds new faults in lines that had not changed, and each fix round adds more lines with more faults. In one bad week the owner's lab ran about 110 builds and closed few goals, because branches had grown past their limits and too many lanes ran at once. Small changes usually pass in one or two rounds, because a reviewer can hold the whole change in mind.

So keep each change to about **250 lines of product code** (tests and docs not counted), and add these limits:

- **At most about four lanes of work at once,** so tracks finish instead of all moving slowly.
- **Lines counted with normal formatting.** A builder once squeezed under a line limit by packing logic and turning off the formatter; the spec now forbids that.
- **A simpler rule before a new moving part.** When a fix needs a new background task, restart or watcher, first ask whether a static rule removes the need, because a new moving part in a fix round usually costs another round.
- **A stop rule for fix rounds.** After about three rounds that each find new faults in the same area, stop. Simplify the design or split the change, then continue. One change went through dozens of rounds because each added machinery that created new faults.
- **A written core-size budget.** The trusted core may only grow by raising the budget in the same pull request, and that pull request names the plan to shrink it again. Moving code out of the core is its own series of small pull requests.

Small pieces need somebody who owns the whole. Our pieces all passed, and most were never connected to anything a person could reach. Now every goal has one owner who joins its pieces into one change and proves the result on the installed product: [22 · From busy to done](22-from-busy-to-done.md).

> **Your choice:** 250 lines is where the owner's reviews stopped converging, not a law. A smaller limit means more pieces and more merges; a larger one means fewer pieces and more rounds each. If your rounds keep growing, lower the limit. If small changes merge in one round every time, you may raise it a little.

## How to split a big change

A split only helps if each piece can merge on its own and leave main working. These patterns do that:

| Pattern | Example |
|---|---|
| **Plumbing first, behaviour second** | Piece 1 adds the new type and its tests, unused. Piece 2 wires it in |
| **One caller at a time** | Piece 1 moves one caller to the new path. Pieces 2 to 4 move the rest |
| **Off by default** | Piece 1 adds the feature behind a switch that is off. Piece 2 turns it on with tests |
| **Read path, then write path** | Piece 1 reads the new format. Piece 2 writes it |
| **Refactor, then change** | Piece 1 is a pure move with no behaviour change. Piece 2 is the small real change, easy to review |

Each piece gets its own spec, its own reviews and its own receipts.

### Re-cutting a change that already went through review

Sometimes a large branch that was already reviewed has to be re-cut into smaller pieces. Reviewing only the pieces can miss something lost or changed in the cutting, and re-reviewing the whole branch again wastes the point of splitting. So the lab does both, cheaply: each piece gets its normal reviews, and one extra equivalence review checks that the pieces together match the reviewed branch, with nothing dropped or added (compare the reviewed head with the head after the last piece).

## Reviews: two families, plus a third when it is free

Two reviewer families catch far more than one, but they still share blind spots. When a third family has spare capacity, add it as an extra reader on important changes; its verdict informs, and the two main reviews still decide. In the owner's lab, Codex as an extra reader once found a High that both main reviewers had missed.

Reviews also need a method, not just a prompt. The strict method in [templates/review-prompt.md](../templates/review-prompt.md) makes the reviewer list every claim the change makes and record a break attempt for each one, so a PASS means "I tried to break each claim and could not", not "it looks fine".

### Overriding a reviewer's HOLD

Sometimes a reviewer is simply wrong. But an orchestrator under pressure to close checks is exactly the wrong judge of an inconvenient finding, so an override needs a trail. The orchestrator may override a HOLD only by writing the reason in the alert log and in the pull request, quoting the finding and the code that answers it, and having a second family or the owner check that reason before the change moves on. A finding it cannot answer in writing is not a false positive.

### The known-bug benchmark

"Test every reviewer against bugs you already know about" is only useful if the test is the same every time. A small frozen benchmark makes it so:

1. **Freeze 8 to 10 diffs.** About five real past faults from your own history (a missed caller, an ordering or lock race, a crash between two writes, a platform build problem, a test that passes without the rule) and three to five clean diffs with no fault.
2. **Write down the expected answer** for each: which finding a good reviewer must raise, or "clean".
3. **Run each candidate reviewer** on every diff through [scripts/run-review.sh](../scripts/run-review.sh), with the same prompt you use for real reviews.
4. **Score three numbers:** faults caught, faults missed, and false alarms (a HOLD on a clean diff).
5. **Decide the role from the score.** A reviewer that misses known faults is an extra reader only; one that catches them with few false alarms can hold a review slot.
6. **Re-measure later,** for example after about 20 real reviews or any change of model, prompt or engine.

The lab's own run of this idea, with its numbers, is in [07 · Lessons, section 12](07-lessons.md#12-running-local-models-as-coders-and-reviewers).

## Stacked pieces

Waiting for piece 1 to merge before starting piece 2 leaves builders idle. Stacking avoids the wait: piece 2 is built on piece 1's branch while piece 1 is still in review.

```mermaid
flowchart LR
    main["main"] --> p1["piece 1<br/>PR open"] --> p2["piece 2<br/>built on piece 1"] --> p3["piece 3<br/>built on piece 2"]
```

When a lower piece changes, the change has to flow up the stack before anything above it builds again:

```mermaid
flowchart TD
    a["piece 1, round 1"] -->|review finds a fault| b["piece 1, fix round 2<br/>new head"]
    b -->|merge piece 1's new head into piece 2| c["piece 2 refreshed"]
    c -->|merge piece 2's new head into piece 3| d["piece 3 refreshed"]
    c --> e["piece 2: next build, reviews and receipts"]
    x["piece 2 built on piece 1's OLD head"] -.->|skipping the refresh| y["the fixed bug comes back"]
```

A stack goes wrong when an upper piece is built on an old version of a lower one, so:

- **Stack on the newest head.** If piece 1 gets a fix round, merge piece 1's new head into piece 2 before building piece 2's next round. A stack built on an old head re-creates bugs the base already fixed.
- **Refresh from the bottom, in order:** piece 1 into 2, then 2 into 3.
- **Check open pull requests before writing a spec.** A plan written from main alone cannot see work already in flight, so list the open PRs for the same goal and stack on them, or you build the same thing twice.
- **Trial-merge lanes that are close to merging** before the first one lands, so you see conflicts early.
- **Have a non-builder family read any merge of main that resolved conflicts** (`git show --remerge-diff`) before it goes forward, because conflict fixes are new code nobody reviewed.

## Receipts at the exact head

A test run of an older commit proves nothing about the new one: one commit of difference is enough to break a test. A receipt is therefore tied to one exact commit and saved with its hash, the host, the pass and fail counts, the exit code and the time. [scripts/receipt-remote.sh](../scripts/receipt-remote.sh) makes one.

Each of these rules closes a way a receipt once lied in the owner's lab:

- **Commit first, then run the receipt.** A run of a folder with uncommitted changes is not a receipt of anything.
- **Run the full suite, never a name filter.** Filters miss tests in other modules that read the files you changed. Two reviewers once passed a change whose full-suite run then found two failing tests.
- **Check the count is the size you expect.** A suite that "passed" in a fraction of its usual time may have run zero tests because the disk was full or a step was cut off. The receipt script marks a run with too few results as INCOMPLETE.
- **Read the exit code of every step,** not just the test counts. A suite can pass while its lint step failed.
- **Test Mac and Linux at the same commit.** Some bugs live on one platform only, and a port that compiles cleanly can still fail many tests when actually run there.
- **Run one suite per machine at a time.** Overlapping suites cause false failures, so a failure from an overlapping run is unproven until a solo rerun.
- **Record a steady clock beside the wall clock.** On a loaded machine the wall clock can step backwards, so timing failures from a loaded run are suspect until a quiet rerun.
- **Run history-reading tests on a real checkout.** A receipt copies files with `git archive`, so it has no git history, and tests that read history fail there. Run those few on a real git checkout pinned to the same commit (`git checkout --detach <commit>`, then confirm `git rev-parse HEAD` matches) and record it as part of the same receipt.
- **Keep one written skip list per machine** for tests that cannot run there (for example ones that need a live external node). Use the same list on every run and review it when it changes, so a skip never hides a real failure.

## Testing against the latest main

Main keeps moving, so a branch that was green yesterday can fail today. A pull request's CI tests the PR **merged with the current main**, not the branch alone, and that is the result that counts. To stay ahead of it:

- **Use a merge queue.** It tests each PR against the latest main, plus anything ahead of it in the queue, before it lands.
- **Merge current main into the branch before the final receipt,** especially after any merge that added a test which checks the whole codebase.
- **Check main's own CI after each merge.** Two PRs can each pass alone and break main together, and then every later PR inherits the failure. When a PR fails a test it does not touch, check main first before calling it flaky.
- **When CI fails right after a merge with main, check the merged tree first.** A change can compile alone and break together: one side adds fields to a struct while main adds a new place that builds it.
- **Hold other pushes while a PR sits in the merge queue,** because each push starts a CI run that competes for the same runners.
- **Treat a cancelled check as a failure** (for example, one GitHub stopped at its time limit) until a rerun says otherwise.

How a mission becomes these changes in the first place, and how merged changes are counted as progress, is in [17 · From mission to merge](17-mission-to-merge.md). How CI and the merge queue are set up is in [19 · GitHub CI](19-github-ci.md).

Next: [05 · Operations](05-operations.md)
