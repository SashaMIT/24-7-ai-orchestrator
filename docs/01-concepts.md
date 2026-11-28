# 01 · Concepts

A lab that runs while you sleep needs three things: someone always awake to decide what happens next, workers that each have one clear job, and checks that no single AI can pass on its own. This page explains the roles that provide them, why different AI families review each other, and how quotas are paced.

## The roles

When one AI plans, writes and approves its own work, its mistakes go straight through. Splitting the work into roles means every result is checked by someone who did not produce it, and each worker is used for what it does best. Each role is a slot: a cloud AI or a model on your own hardware can fill it, and you can move a slot between them whenever your hardware, quotas or results change. The options this lab uses, and what each role never does:

| Role | Cloud option | Local option | What it does | What it never does |
|---|---|---|---|---|
| **Owner** | You | | Sets goals, makes decisions, logs in to tools, approves anything public, costly or destructive | Babysits jobs |
| **Orchestrator** | [Claude Code](https://github.com/anthropics/claude-code), Claude Opus 5.5, high effort, on an always-on Mac | | Plans, writes specs, assigns jobs, checks every result, commits for sandboxed builders, makes tiny merge fixes, opens PRs, merges under written rules, reports in plain words | Writes most of the code; acts outside its standing brief |
| **Main builder** | [Grok](https://x.ai) 4.7 via [Cursor](https://cursor.com/cli)'s agent CLI, `grok-4.7-xhigh` | [DeepSeek](https://huggingface.co/deepseek-ai) V4 Flash on the DGX Sparks, served by [TensorFold](https://github.com/ashhart/TensorFold) | Writes the code, one spec at a time, in its own git worktree, and commits locally | Push, merge, review |
| **Builder** | OpenAI [Codex CLI](https://github.com/openai/codex), `gpt-6-astra` at `xhigh` | [GLM-5.3-Flash](https://huggingface.co/zai-org) on the Mac Studios, served by [TensorFold](https://github.com/ashhart/TensorFold) | Test fixes, smaller slices, designs | Push, merge, review its own work |
| **First reviewer** | Gemini 4 via Google's [Antigravity CLI](https://antigravity.google): `gemini-4-neon-high` by default, `gemini-4-carbon-high` for the hardest reviews, read-only plan mode | GLM-5.3-Flash on the Mac Studios, with the strict review prompt | Reviews every change; also audits the whole program | Edit the code it reviews |
| **Second reviewer** | Codex CLI (read-only sandbox) or Gemini, whichever is not the builder's family | DeepSeek V4 Flash on the DGX Sparks | A second, independent review of every change, plus designs | Edit the code it reviews; get briefs with secrets in them |
| **Build and test machines** | GitHub CI runners | Mac Studios (also serving local models and builds) and an x86 Linux box | Every full test-suite run at the exact commit, saved as a receipt, plus builds | Test a commit other than the one named |
| **GitHub** | Pull requests, CI, merge queue | | Final automatic proof, tested against the latest main | Merge anything with a red check |

### The orchestrator is a manager, not a typist

The orchestrator's quota is the scarcest thing in the lab, and the decisions it makes are the ones nobody else can. So Claude spends its quota on thinking: deciding what to build next, writing a tight spec, reading results, catching a reviewer's mistake and choosing the next step. Bulk typing goes to whichever builders fill the builder slots, cloud or local, and every full test run happens on your own machines with no per-token bill.

In practice, a good orchestrator turn looks like this:

1. Read the alert log and the heartbeat's ACTION lines.
2. For each finished job, check the result against the evidence, not the worker's summary.
3. Start the next job for every idle worker.
4. Merge what passed every gate.
5. Tell the owner in a few plain sentences what moved and what is blocked.

### Builders work in their own copy

Two builders editing the same folder overwrite each other, and one broken build can spoil another's. A git worktree avoids that: it is a separate folder on its own branch that shares the repository's history. So each builder, cloud or local, gets its own worktree and commits locally only. Some builders (Codex, in this lab) run in a sandbox that cannot reach other machines, and without help cannot write the shared git metadata of a linked worktree (run-build.sh gives Codex that folder with `--add-dir`). For them the orchestrator first runs the checks the sandbox blocked (for example tests that need network), then commits.

### Reviewers end with a verdict line

The orchestrator cannot read every review in full at 3 a.m. and still keep the lab moving. So every review ends with exactly one machine-readable line, which scripts pick up: `VERDICT: PASS` or `VERDICT: HOLD (n, ...)`. The strict prompt that asks for it is in [templates/review-prompt.md](../templates/review-prompt.md).

## Who writes what

When two workers both think a job is theirs, it gets done twice; when neither does, it is not done at all. And a worker that writes something should never be the one who approves it. A delegation matrix settles both questions in one table:

| Who | Writes |
|---|---|
| Owner | Decides direction, approves anything public or with money, reads plain-language reports |
| Claude (orchestrator) | Specs, review briefs, glue scripts, PR descriptions, status pages, decisions log. Commits for sandboxed builders. Tiny merge fixes only |
| Builder slot: Grok via Cursor, Codex, or a local model (DeepSeek on the Sparks, GLM on the Mac Studios) | Product code, test fixes, smaller slices |
| Reviewer slots: Gemini, Codex (read-only), or a local model (DeepSeek, GLM) | Reviews and audits, each from a family other than the builder's |
| Design work: Codex or DeepSeek | Designs when the shape of a change is unclear |
| Build and test machines | Receipts, and builds |
| A separate grader agent | Booking grades against the exact check wording (see [17 · From mission to merge](17-mission-to-merge.md)) |

The rule behind it: **the designer of a fix never reviews it, and a builder's family never reviews its own work.**

> **Your choice:** with fewer tools, one worker will hold several rows. Keep the rule anyway: whoever wrote or designed something does not review it.

## Why different AI families review each other

A model is weakest at spotting its own kind of mistake. Code written by one model and reviewed by the same model tends to pass with the same blind spot intact. In the owner's lab, each family has caught serious faults that another reviewer passed, and no single reviewer catches everything. That is why the lab follows one rule:

> The builder's AI family never reviews its own work. Every change gets two reviews from two other families.

<p align="center"><img src="../images/blind-spots.svg" alt="Left: one AI family builds and reviews, and its blind spot passes into main. Right: two other families review, and the builder's blind spot falls inside what they catch." width="760"></p>

Whoever fills the builder slot, the two reviewers come from the two families left over. Some common pairings:

| Builder | Reviewer 1 | Reviewer 2 |
|---|---|---|
| Grok via Cursor | Gemini | DeepSeek |
| Codex | Gemini | DeepSeek |
| DeepSeek (local) | Gemini | Codex (read-only) or GLM |
| GLM (local) | Gemini | DeepSeek |

Two reviews only help if their verdicts are read honestly, so two more rules come with this:

- **A PASS from one family does not cancel a specific HOLD from another.** If one reviewer names a concrete fault, the orchestrator checks that fault against the code before booking either verdict.
- **Some reviewers are too lenient.** Test every reviewer's prompt against bugs you already know about (the known-bug benchmark in [04 · Pipeline](04-pipeline.md#the-known-bug-benchmark)). If it misses them, make the prompt stricter or use that model only as an extra reader.
- **A local model is never the only strict review family on core code.** On code that runs in the product, at least one of the two reviewers must have been measured as strict on known bugs. A local model can be the other one, and can be both on tests and docs.

Two families still share some blind spots. When a third family has spare capacity, it costs little to add it as an extra reader on important changes. In the owner's lab, Codex as an extra reader once found a High that both main reviewers had missed.

> **Your choice: how many reviewers.** Two families is the owner's rule for every change, because one reviewer alone passed faults the other caught. With only one other tool (Tier 1), one review plus a full test run still beats no review: set `MIN_REVIEWERS=1` in `~/office/lab.env`, and add the second family as soon as you can. For changes with no product code (docs, tests, scripts), you may decide one reviewer plus green CI is enough. Write whichever you choose into the standing brief.

## Local machines can code, review, or both

A machine with no per-token bill is wasted if it is locked into one role while other work queues. So local models in this lab fill whichever slot the lab needs most: building, reviewing, designs, or several at once. DeepSeek on the Sparks can build or review and writes designs. GLM on the Mac Studios can build or review. The Mac Studios and the Linux box run every full test suite. Any local model moves into a builder slot through the same builder lane and the same rules as a cloud builder: written spec, time cap, removed-line check, review by a different family.

With 512 GB of unified memory each, enough to hold 300B+ mixture-of-experts weights alongside builds and tests, one Mac Studio can serve a large model, run builds and run a full test suite at the same time, and the owner approved running builders, testers and local AI together on them. A model running beside a full test suite slows the test run, though, so sharing needs care:

- **Protect test-run integrity:** a fresh checkout at the exact commit, its own build folder, never a builder's folder.
- **Cap builds while a test run is going.**
- **Give each machine a main job.** For a while one Studio ran GLM full time while the other ran every test suite.

> **Your choice:** what your local machines do. If your local model is strong at writing code, let it build and keep a reviewer from another family. If it reads more carefully than it writes, use it for reviews. Measure it first either way (see [07 · Lessons](07-lessons.md#12-running-local-models-as-coders-and-reviewers)).

## Quotas

A subscription that runs out on Thursday leaves its lane empty until the reset, and the lab slows down for days. Most frontier subscriptions have a weekly allowance, so the lab treats quota as a budget to pace across the week rather than a tank to drain. Local slots have no quota, which is one reason to fill them. The table shows how each worker's quota is used and paced.

| Worker | How it is used | Pacing rule |
|---|---|---|
| Claude (orchestrator) | Planning, specs, checking, commits, merging, reporting | Codes little. Spends quota on decisions, not typing |
| Gemini (Antigravity CLI) | Reviews: `gemini-4-neon-high` by default, `gemini-4-carbon-high` for the hardest | About 13 to 14% of the weekly limit per day, so the allowance lasts all seven days |
| Grok (Cursor) and Codex | Builds, and Codex also reviews or designs | Watch each account's usage; when one runs out, move its work to another builder, cloud or local |
| DeepSeek and GLM (local) | Builds, reviews, designs | No quota. Keep them busy, one job per machine at a time |
| Build and test machines (local) | Every full test run, plus builds | No quota. One full suite per machine at a time |

Pacing only works if someone watches the numbers, so the orchestrator does this every day:

- **Check usage at the start of each day.** Most CLIs show it. Write the number in the orchestrator's notes.
- **Spend the daily share, not more.** If Gemini reaches its share by mid-afternoon, the rest of the day's reviews wait, or go to a different family (a local model counts), never to the builder's own.
- **Save the strongest model for the hardest jobs.** A security-sensitive change gets the top model. A typo fix does not.
- **Have a fallback for every lane.** When a builder account runs out, the orchestrator moves its work to another builder, cloud or local, the same hour.

> **Your choice: the daily share.** 1/7 of a weekly allowance (about 14%) spreads it evenly. Pick a smaller share if you want a reserve for urgent work late in the week, or a larger one on days you know will be busy, as long as the week adds up.

## Key words

These words appear throughout the docs and the scripts, so it helps to fix their meaning once.

| Word | Meaning |
|---|---|
| **Slot** | A role (builder, reviewer, designer) that a cloud AI or a local model can fill |
| **Spec** | The written job for a builder: what, why, how to prove it, size limit |
| **Brief** | The written job for a reviewer: the spec, the change, the review prompt |
| **Round** | One build or fix pass, followed by its reviews |
| **Receipt** | A saved log of a full test-suite run at one exact commit, with pass and fail counts |
| **Ended line** | The one line every job writes to the alert log when it finishes, for example `ended: VERDICT login-r2 gemini PASS` |
| **ACTION line** | A line the heartbeat prints when something needs the orchestrator, for example `ACTION idle-worker: deepseek` |
| **Standing brief** | The file that tells the orchestrator its goal, its rules and what needs the owner's yes |

Next: [02 · Hardware](02-hardware.md)
