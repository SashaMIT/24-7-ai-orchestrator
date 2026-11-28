# 24/7 AI Orchestrator

A blueprint for a hybrid AI lab where one Claude Code session runs around the clock as the lead engineer. It plans the work, hands jobs to other frontier AIs (builders and reviewers from different AI families), sends bulk work to local models on your own machines, checks every result against real test runs, and reports to you in plain words. You steer it from your phone and approve anything that matters. This repo is the setup, the specs and the strategy, written so you can start from zero with one Mac and grow from there.

> "A lot of my work now is local (roughly 60%) with most coding happening on machines besides me with unlimited tokens using DeepSeek and GLM Flash. Frontier side, Claude is for AI orchestrating, Gemini for auditing/QA and Grok supporting review. Claude Opus on High effort runs 24/7, directs jobs, works through milestones, runs tests, monitors heat, and has quota left by end of week. Same with Gemini, Claude orchestrates to use 14% per day in quota via CLIs so cloud side is always consistent and local machines never idle. I think most companies and labs should be first working towards this hybrid structure before 100% local with intelligence ownership for IP protection and privacy."
>
> [@sash__mit](https://x.com/sash__mit), 28 Nov 2026

---

## Why hybrid

Going fully local today means giving up the strongest models. Going fully cloud means renting all of your intelligence, sending all of your code out, and stopping when a quota runs out. A hybrid lab sits in between and moves toward local over time.

| Reason | What it means in practice |
|---|---|
| **Intelligence ownership** | Models running on your own machines are yours. They do not change, disappear or get rate-limited without your say. Every job you move local is a job nobody can take away. |
| **IP protection** | Most code and drafts never leave your network. Cloud AIs see only what a job needs, and briefs are checked for private data before they go out. |
| **Privacy** | Customer data, keys and internal paths stay local. The rules in [docs/06-safety.md](docs/06-safety.md) make that a habit, not a hope. |
| **Cost** | Local models have no per-token bill, so they can run all night. Frontier subscriptions are spent on what they are best at: orchestrating, hard reviews and audits. Quotas are paced so they last the whole week. |
| **Quality** | Code built by one AI family is reviewed by two others. Different families miss different things. |

The path: start with frontier tools doing most of the work, then move steady, repeatable jobs (reviews, design checks, routine builds) to local models as your hardware grows. The owner's lab is at roughly 60% local today.

---

## How it fits together

```mermaid
flowchart TB
    you["You<br/>Claude app on your phone<br/>goals, decisions, approvals"]
    orch["Orchestrator: Claude Code, Opus, high effort<br/>always-on Mac mini<br/>plans, assigns, checks, merges, reports"]
    alerts[("Alert log<br/>one 'ended:' line per job")]
    subgraph cloud["Frontier AIs (subscriptions, paced quotas)"]
        builders["Builders<br/>Cursor agent CLI (Grok), Codex CLI<br/>own git worktree, commit locally, never push"]
        gemini["Reviewer: Gemini CLI<br/>audits and QA"]
    end
    subgraph local["Local machines (unlimited tokens)"]
        sparks["4 x DGX Spark<br/>DeepSeek: always-on reviewer and designer"]
        studios["2 x Mac Studio<br/>GLM via MLX, full test-suite receipts"]
        linux["x86 Linux box<br/>Linux test receipts"]
    end
    gh["GitHub<br/>pull requests, CI, merge queue"]

    you <--> |Remote Control| orch
    orch --> |spec| builders
    orch --> |brief| gemini
    orch --> |brief| sparks
    orch --> |exact commit| studios
    orch --> |exact commit| linux
    builders --> alerts
    gemini --> alerts
    sparks --> alerts
    studios --> alerts
    linux --> alerts
    alerts --> |wakes| orch
    orch --> |PR and merge under rules| gh
```

Two things wake the orchestrator: a heartbeat every 15 minutes, and the alert log, which gets one line the moment any job ends. Each time it wakes it reads what happened, starts the next job, restarts anything that is down and tells you where things stand.

---

## What you need: three budget tiers

You do not need the full lab to start. Each tier works on its own.

| | Tier 1: Start | Tier 2: Grow | Tier 3: Full lab (the owner's setup) |
|---|---|---|---|
| **Orchestrator host** | A Mac you already own, set to never sleep | A dedicated Mac mini on a UPS | Mac mini, UPS, remote KVM, Tailscale |
| **Orchestrator** | Claude Code on a plan that allows heavy daily use | Same | Claude Code, Opus, high effort, 24/7 |
| **Other AI tools** | One CLI from another family (for example Gemini CLI or Codex CLI) | Two or three CLIs, so builder and both reviewers are different families | Cursor agent CLI (Grok), Codex CLI, Gemini CLI |
| **Local models** | None yet | One GPU box (one DGX Spark, or a Linux PC with an NVIDIA GPU) serving an open model | 4 x DGX Spark (DeepSeek), 2 x Mac Studio (GLM via MLX) |
| **Test machines** | The same Mac, plus GitHub CI | Add one Linux machine | 2 x Mac Studio and one x86 Linux box, receipts at the exact commit |
| **Network and backup** | Your home router | Fixed addresses for every machine | 400G-class switch for the Sparks, NAS backups, Tailscale |

Full specs and cheaper alternatives are in [docs/02-hardware.md](docs/02-hardware.md).

---

## Quick start

1. **Keep a Mac awake.** In Terminal: `sudo pmset -a sleep 0` and `sudo pmset -a autorestart 1`.
2. **Install Claude Code** and open it in a new folder, for example `~/office`. This is the orchestrator's home.
3. **Copy [templates/STANDING-BRIEF.md](templates/STANDING-BRIEF.md)** into `~/office` and fill in your goal, what "done" means, and what Claude may do alone.
4. **Install one other AI CLI** and log in to it yourself. Claude never types your passwords.
5. **Copy the [scripts/](scripts/)** into `~/office/scripts`. They are templates; Claude will adapt them to your machines with you.
6. **Paste [templates/first-prompt.md](templates/first-prompt.md)** as your first message, fill in the brackets, and let Claude set up the heartbeat, the alarms and the first worker.
7. **Turn on Remote Control** so you can talk to the same session from your phone.

Then add one worker or machine at a time, and check each one works before the next. The full walk-through is [docs/03-setup.md](docs/03-setup.md).

---

## The docs

| Doc | What it covers |
|---|---|
| [01 Concepts](docs/01-concepts.md) | The roles, why different AI families review each other, and quotas |
| [02 Hardware](docs/02-hardware.md) | The real kit with specs, cheaper options, power, remote access, heat, networking |
| [03 Setup](docs/03-setup.md) | Step by step from zero to a working orchestrator |
| [04 Pipeline](docs/04-pipeline.md) | The six gates, the merge rule, the size rule, stacked pieces, receipts |
| [05 Operations](docs/05-operations.md) | Heartbeat, alarms, queues and locks, disk, night rules, quota pacing, reports |
| [06 Safety](docs/06-safety.md) | What the orchestrator may do alone, and what needs your yes |
| [07 Lessons](docs/07-lessons.md) | What went wrong in a real lab, and what we do now |
| [08 Beyond code](docs/08-beyond-code.md) | Running research, content and operations work the same way |

**Templates:** [STANDING-BRIEF.md](templates/STANDING-BRIEF.md), [first-prompt.md](templates/first-prompt.md), [spec-template.md](templates/spec-template.md), [review-prompt.md](templates/review-prompt.md)

**Scripts (templates to adapt):** [heartbeat-check.sh](scripts/heartbeat-check.sh), [alert-watch.sh](scripts/alert-watch.sh), [idle-alarm.sh](scripts/idle-alarm.sh), [run-build.sh](scripts/run-build.sh), [run-review.sh](scripts/run-review.sh), [on-round-done.sh](scripts/on-round-done.sh), [receipt-remote.sh](scripts/receipt-remote.sh), [queue-lock.sh](scripts/queue-lock.sh), [disk-guard.sh](scripts/disk-guard.sh)

```
24-7-ai-orchestrator/
├── README.md
├── docs/          01 to 08, read in order
├── templates/     standing brief, first prompt, spec, strict review prompt
└── scripts/       generic bash templates: heartbeat, alarms, build, review, receipts, locks, disk
```

---

## FAQ

**What are the specs of the machines?**
Orchestrator: a Mac mini that never sleeps, on a UPS, with a GL.iNet Comet remote KVM. Local AI: 4 x NVIDIA DGX Spark running DeepSeek (V4 Flash), GPU clock capped at about 1300 MHz, one job per Spark, with an automatic heat guard. Test and local models: 2 x Mac Studio, Apple M5 Ultra, 512 GB unified memory, 4 TB SSD each, running full test suites and GLM via MLX. Linux tests: one x86 gaming laptop running Linux under WSL, which matches the chip family of GitHub's CI runners. A MikroTik CRS812 switch (400G/200G/50G ports) for the Sparks, a NAS for backups, Tailscale for remote access. The owner's own laptop is an Apple M5 Pro with 48 GB. Details in [docs/02-hardware.md](docs/02-hardware.md).

**Can a non-technical person do this?**
Yes, if you start small and accept a learning curve. Claude does the technical setup: it writes the scripts, explains what each one does, and asks before anything risky. Your job is to set the goal, log in to each tool yourself, and say yes or no to the decisions it brings you. Start with Tier 1 (one Mac, Claude and one other tool) and get that running for a week before adding machines. Expect to ask "what does this mean?" a lot. Plain-language explanations are part of the orchestrator's job, and the standing brief says so.

**I already pay for frontier subscriptions. How do I get more value from local machines?**
Give local models the work that is steady and high in volume: second reviews, design checks, routine builds and anything that runs overnight. They have no quota, so they should never sit idle. Keep frontier models for orchestrating, the hardest reviews and audits. Pace each subscription so it lasts the week (the owner uses about 14% of Gemini's weekly allowance a day). The orchestrator's heartbeat flags any idle machine, so an unused GPU becomes an action, not a forgotten box. See [docs/01-concepts.md](docs/01-concepts.md) and [docs/05-operations.md](docs/05-operations.md).

**Does it work for business tasks, not just code?**
The pattern does: a written brief, one AI does the work, two others check it, an objective check where one exists, and a human yes before anything goes out. Code is the easiest case because tests give a hard pass or fail. For research, content and operations the checks are weaker, so the human approval matters more. See [docs/08-beyond-code.md](docs/08-beyond-code.md) for an honest take.

**Does Claude write the code?**
Very little. Its quota goes on planning, writing specs, checking results and deciding what happens next. That is why it can run all week on high effort and still have quota left.

**What does it cost?**
It depends on your tier and which subscriptions you already have. This repo does not quote prices because they change; check each vendor's current plans. The design goal is that frontier quotas last the full week and local machines absorb the rest.

**Is it safe to leave running overnight?**
Only after the rules in [docs/06-safety.md](docs/06-safety.md) are written into your standing brief. The most important night rule: never run a command that might wait for an approval prompt. One such command froze the owner's orchestrator for six hours.

---

## Credits

Built and run by [@sash__mit](https://x.com/sash__mit). The lab described here builds real software every day; everything in this repo comes from running it, including the mistakes in [docs/07-lessons.md](docs/07-lessons.md).

Licensed under MIT. See [LICENSE](LICENSE).
