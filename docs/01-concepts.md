# 01 · Concepts

A lab that runs while you sleep needs three things: someone always awake to decide what happens next, workers that each have one clear job, and checks that no single AI can pass on its own. This page explains the roles that provide them, why different AI families review each other, and how quotas are paced.

## The roles

When one AI plans, writes and approves its own work, its mistakes go straight through. Splitting the work into roles means every result is checked by someone who did not produce it, and each worker is used for what it does best. The table below shows who does what in the owner's lab today, and what each role never does.

| Role | Who does it (owner's lab) | What it does | What it never does |
|---|---|---|---|
| **Owner** | You | Sets goals, makes decisions, logs in to tools, approves anything public, costly or destructive | Babysits jobs |
| **Orchestrator** | [Claude Code](https://github.com/anthropics/claude-code), Opus, high effort, on an always-on Mac | Plans, writes specs, assigns jobs, checks every result, commits for sandboxed builders, makes tiny merge fixes, opens PRs, merges under written rules, reports in plain words | Writes most of the code; acts outside its standing brief |
| **Main builder** | [Grok](https://x.ai), via [Cursor](https://cursor.com/cli)'s agent CLI (cloud) today; [DeepSeek](https://huggingface.co/deepseek-ai) on the local Sparks filled this slot in mid-November | Writes most of the code, one spec at a time, in its own git worktree, and commits locally | Push, merge, review |
| **Builder** | OpenAI [Codex CLI](https://github.com/openai/codex) (cloud) today; GLM on the local Mac Studios filled this slot from 22 to 25 November | Test fixes, smaller slices, designs. Its sandbox cannot commit or reach other machines, so the orchestrator commits for it | Push, merge, review its own work |
| **First reviewer** | [Gemini CLI](https://github.com/google-gemini/gemini-cli) (cloud): fast model by default, strongest model for the hardest reviews | Reviews every change; also did an independent audit of the whole program | Edit the code it reviews |
| **Second reviewer** | [DeepSeek V4 Flash](https://huggingface.co/deepseek-ai) on 4 x [DGX Spark](https://www.nvidia.com/en-us/products/workstations/dgx-spark/), served by [TensorFold](https://github.com/ashhart/TensorFold) (local) | The second review family on every change, plus design work | Edit the code it reviews; get briefs with secrets in them |
| **Test machines** | 2 x Mac Studio and an x86 Linux box (local) | Every full test-suite run, at the exact commit, saved as a receipt | Test a commit other than the one named |
| **Local model** | [GLM-5.3-Flash](https://huggingface.co/zai-org) on the Mac Studios, served by TensorFold (local): builder and reviewer in late November, test use today | Test use only since late November. It was tried as a builder and paused after a build timed out | Build production code today |
| **GitHub** | Pull requests, CI, merge queue | Final automatic proof, tested against the latest main | Merge anything with a red check |

### The orchestrator is a manager, not a typist

The orchestrator's quota is the scarcest thing in the lab, and the decisions it makes are the ones nobody else can. So Claude spends its quota on thinking: deciding what to build next, writing a tight spec, reading results, catching a reviewer's mistake and choosing the next step. Bulk typing goes to builders on other subscriptions, and the second review and every test run happen on local machines with no per-token bill.

In practice, a good orchestrator turn looks like this:

1. Read the alert log and the heartbeat's ACTION lines.
2. For each finished job, check the result against the evidence, not the worker's summary.
3. Start the next job for every idle worker.
4. Merge what passed every gate.
5. Tell the owner in a few plain sentences what moved and what is blocked.

### Builders work in their own copy

Two builders editing the same folder overwrite each other, and one broken build can spoil another's. A git worktree avoids that: it is a separate folder on its own branch that shares the repository's history. So each builder gets its own worktree and commits locally only. Some builders (Codex, in this lab) run in a sandbox that cannot write git metadata or reach other machines, and the orchestrator commits for them.

### Reviewers end with a verdict line

The orchestrator cannot read every review in full at 3 a.m. and still keep the lab moving. So every review ends with exactly one machine-readable line, which scripts pick up: `VERDICT: PASS` or `VERDICT: HOLD (n, ...)`. The strict prompt that asks for it is in [templates/review-prompt.md](../templates/review-prompt.md).

## Who writes what

When two workers both think a job is theirs, it gets done twice; when neither does, it is not done at all. And a worker that writes something should never be the one who approves it. A delegation matrix settles both questions in one table:

| Who | Writes |
|---|---|
| Owner | Decides direction, approves anything public or with money, reads plain-language reports |
| Claude (orchestrator) | Specs, review briefs, glue scripts, PR descriptions, status pages, decisions log. Commits for sandboxed builders. Tiny merge fixes only |
| Grok via Cursor | Product code (main builder) |
| Codex | Test fixes, smaller slices, designs |
| Gemini | Reviews and audits |
| DeepSeek (local) | Second reviews and designs |
| Test machines | Receipts |
| A separate grader agent | Booking grades against the exact check wording (see [17 · From mission to merge](17-mission-to-merge.md)) |

The rule behind it: **the designer of a fix never reviews it, and a builder's family never reviews its own work.**

> **Your choice:** with fewer tools, one worker will hold several rows. Keep the rule anyway: whoever wrote or designed something does not review it.

## Why different AI families review each other

A model is weakest at spotting its own kind of mistake. Code written by one model and reviewed by the same model tends to pass with the same blind spot intact. In the owner's lab, each family has caught serious faults that another reviewer passed, and no single reviewer catches everything. That is why the lab follows one rule:

> The builder's AI family never reviews its own work. Every change gets two reviews from two other families.

With Grok and Codex as builders, the pairing is simple: Gemini in the cloud and DeepSeek on local hardware review everything.

| Builder | Reviewer 1 (cloud) | Reviewer 2 (local) |
|---|---|---|
| Grok via Cursor | Gemini | DeepSeek |
| Codex | Gemini | DeepSeek |

Two reviews only help if their verdicts are read honestly, so two more rules come with this:

- **A PASS from one family does not cancel a specific HOLD from another.** If one reviewer names a concrete fault, the orchestrator checks that fault against the code before booking either verdict.
- **Some reviewers are too lenient.** Test every reviewer's prompt against bugs you already know about. If it misses them, make the prompt stricter or use that model only as an extra reader.

Two families still share some blind spots. When a third family has spare capacity, it costs little to add it as an extra reader on important changes. On 28 Nov, Codex as an extra reader found a High that both main reviewers had missed.

> **Your choice: how many reviewers.** Two families is the owner's rule for every change, because one reviewer alone passed faults the other caught. With only one other tool, one review plus a full test run still beats no review; add the second family as soon as you can. For changes with no product code (docs, tests, scripts), you may decide one reviewer plus green CI is enough. Write whichever you choose into the standing brief.

## Local machines can code, review, or both

A machine with no per-token bill is wasted if it is locked into one role while other work queues. So local machines in this lab do whatever the lab needs most at the time: writing code, reviewing it, or both. The split you see today is a choice, not a limit:

- the Sparks (DeepSeek) review every change and write designs;
- the Mac Studios run full test suites;
- GLM on the Studios is in test use.

It has been different before. In mid-November DeepSeek on the Sparks was also a builder, writing code for top jobs. From 22 to 25 Nov GLM on the Studios built code and reviewed. Its builds were paused after timeouts, and the cloud builders (Grok via Cursor, Codex) took over building. The lab can switch a local model back to building at any time, through the same builder lane and the same rules as any cloud builder (written spec, time cap, review by a different family).

A Mac Studio with 512 GB can serve a model and run builds and tests on the same machine, and the owner approved running builders, testers and local AI together on the Studios. The lab learned that a model running beside a full test suite slows the test run, so sharing needs care:

- **Protect test-run integrity:** a fresh checkout at the exact commit, its own build folder, never a builder's folder.
- **Cap builds while a test run is going.**
- **Give each machine a main job.** For a while Studio 1 ran GLM full time while Studio 2 ran every test suite.

> **Your choice:** what your local machines do. If your local model is strong at writing code, let it build and keep a reviewer from another family. If it is a better reader than writer, use it for reviews. Measure it first either way (see [07 · Lessons](07-lessons.md#12-running-local-models-as-coders-and-reviewers)).

## Quotas

A subscription that runs out on Thursday leaves its lane empty until the reset, and the lab slows down for days. Most frontier subscriptions have a weekly allowance, so the lab treats quota as a budget to pace across the week rather than a tank to drain. The table shows how each worker's quota is used and paced.

| Worker | How it is used | Pacing rule |
|---|---|---|
| Claude (orchestrator) | Planning, specs, checking, commits, merging, reporting | Codes little. Spends quota on decisions, not typing |
| Gemini CLI | First review of every change: fast model by default, strongest model for the hardest reviews | About 13 to 14% of the weekly limit per day, so the allowance lasts all seven days |
| Grok (Cursor) and Codex | Builds | Watch each account's usage; when one runs out, move builds to the other |
| DeepSeek (local) | Second review, designs | No quota. Keep it busy, one job at a time |
| Test machines (local) | Every full test run | No quota. One suite per machine at a time |

Pacing only works if someone watches the numbers, so the orchestrator does this every day:

- **Check usage at the start of each day.** Most CLIs show it. Write the number in the orchestrator's notes.
- **Spend the daily share, not more.** If Gemini reaches its share by mid-afternoon, the rest of the day's reviews wait, or go to a different family, never to the builder's own.
- **Save the strongest model for the hardest jobs.** A security-sensitive change gets the top model. A typo fix does not.
- **Have a fallback for every lane.** When a builder account runs out, the orchestrator moves its work to the other builder the same hour.

> **Your choice: the daily share.** 1/7 of a weekly allowance (about 14%) spreads it evenly. Pick a smaller share if you want a reserve for urgent work late in the week, or a larger one on days you know will be busy, as long as the week adds up.

## Key words

These words appear throughout the docs and the scripts, so it helps to fix their meaning once.

| Word | Meaning |
|---|---|
| **Spec** | The written job for a builder: what, why, how to prove it, size limit |
| **Brief** | The written job for a reviewer: the spec, the change, the review prompt |
| **Round** | One build or fix pass, followed by its reviews |
| **Receipt** | A saved log of a full test-suite run at one exact commit, with pass and fail counts |
| **Ended line** | The one line every job writes to the alert log when it finishes, for example `ended: VERDICT login-r2 gemini PASS` |
| **ACTION line** | A line the heartbeat prints when something needs the orchestrator, for example `ACTION idle-worker: deepseek` |
| **Standing brief** | The file that tells the orchestrator its goal, its rules and what needs the owner's yes |

Next: [02 · Hardware](02-hardware.md)
