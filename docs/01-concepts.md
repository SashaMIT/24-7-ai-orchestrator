# 01 · Concepts

The whole lab rests on three ideas: one manager that never sleeps, workers that each have one clear job, and checks that no single AI can pass on its own.

## The roles

| Role | Who does it (owner's lab) | What it does | What it never does |
|---|---|---|---|
| **Owner** | You | Sets goals, makes decisions, logs in to tools, approves anything public, costly or destructive | Babysits jobs |
| **Orchestrator** | Claude Code, Opus, high effort, on an always-on Mac mini | Plans, writes specs, assigns jobs, checks every result, commits for sandboxed builders, opens PRs, merges under written rules, reports in plain words | Writes most of the code; acts on anything outside its standing brief |
| **Builders** | Cursor's agent CLI (Grok model), OpenAI Codex CLI | Build one spec at a time in their own git worktree and commit locally | Push, merge, review their own work |
| **Reviewers** | Gemini CLI (fast model for most reviews, strongest model for the hardest), DeepSeek on the DGX Sparks | Read the change and its spec, report findings by severity, end with a verdict line | Edit the code they review |
| **Local models** | DeepSeek (V4 Flash) on 4 x DGX Spark; GLM on the Mac Studios via MLX | Unlimited reviews, design checks, small builds, tests of local AI itself | Get briefs with secrets in them |
| **Test machines** | 2 x Mac Studio, one x86 Linux box | Run the full test suite at the exact commit and save a receipt | Test a commit other than the one named |
| **GitHub** | Pull requests, CI, merge queue | Final automatic proof, tested against the latest main | Merge anything with a red check |

### The orchestrator is a manager, not a typist

Claude spends its quota on thinking: deciding what to build next, writing a tight spec, reading results, catching a reviewer's mistake, and choosing the next step. Bulk typing goes to builders on other subscriptions. Bulk reading goes to local models with no quota. That split is why one Claude session on high effort can run all week and still have quota left on the last day.

A good orchestrator day looks like this:

1. Read the alert log and the heartbeat's ACTION lines.
2. For each finished job, check the result against the evidence, not the worker's summary.
3. Start the next job for every idle worker.
4. Merge what passed every gate.
5. Tell the owner in a few plain sentences what moved and what is blocked.

### Builders work in their own copy

Each builder gets its own git worktree: a separate folder on its own branch, sharing the repository's history. Two builders never edit the same files at the same time, and a broken build in one folder cannot touch another. Builders commit locally only. Some builders run in a sandbox that cannot write git metadata or reach other machines; in that case the orchestrator commits for them.

### Reviewers end with a verdict line

Every review ends with exactly one line: `VERDICT: PASS` or `VERDICT: HOLD (n, ...)`. Scripts read the last such line, so the orchestrator can act without reading every review in full. The strict review prompt is in [templates/review-prompt.md](../templates/review-prompt.md).

## Why different AI families review each other

A model is weakest at spotting its own kind of mistake. Code written by one model and reviewed by the same model tends to pass with the same blind spot intact. So the lab follows one rule:

> The builder's AI family never reviews its own work. Every change gets two reviews from two other families.

In the owner's lab this has paid off again and again. Each family has caught serious faults that the other reviewers passed: one is better at logic and security, another at confusing behaviour for the user, another at platform details. No single reviewer catches everything.

| Builder | Reviewer 1 | Reviewer 2 |
|---|---|---|
| Cursor (Grok) | Gemini | DeepSeek (local) |
| Codex | Gemini | DeepSeek (local) |
| A local model | Gemini | A different local model, or Codex |

Two more rules come with this:

- **A PASS from one family does not cancel a specific HOLD from another.** If one reviewer names a concrete fault, the orchestrator checks that fault against the code before booking either verdict.
- **Some reviewers are too lenient.** Test every reviewer's prompt against bugs you already know about. If it misses them, make the prompt stricter or use that model only as an extra reader.

## Quotas

Every frontier subscription has limits, usually a weekly allowance. Run out on Thursday and that worker is gone until Monday. The lab treats quota as a budget to pace, not a tank to drain.

| Worker | How it is used | Pacing rule |
|---|---|---|
| Claude (orchestrator) | Planning, specs, checking, merging, reporting | Codes little. Spends quota on decisions, not typing |
| Gemini CLI | Most reviews on the fast model; the strongest model only for the hardest reviews | About 14% of the weekly allowance per day, so 7 days use about 98% |
| Cursor (Grok) and Codex | Builds | Watch each account's usage; when one runs out, move builds to the other |
| DeepSeek, GLM (local) | Reviews, design checks, small builds | No quota. Keep them busy around the clock, one job per machine |

How pacing works in practice:

- **Check usage at the start of each day.** Most CLIs show it. Write the number in the orchestrator's notes.
- **Spend the daily share, not more.** If Gemini is at 14% by mid-afternoon, the rest of the day's reviews go to local models.
- **Save the strongest model for the hardest jobs.** A security-sensitive change gets the top model. A typo fix does not.
- **Have a fallback for every lane.** When a builder account runs out, the orchestrator moves its work to another builder the same hour.

The goal is a cloud side that is steady all week and a local side that never idles. In the owner's words: "cloud side is always consistent and local machines never idle."

## Key words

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
