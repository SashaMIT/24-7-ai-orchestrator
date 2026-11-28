# 10 · Costs

A lab that costs more than the work it does is a hobby, and most of its costs are easy to miss until the bills arrive. This page lists every cost the lab has, how to start cheap, and how to tell when local hardware pays for itself. It gives no price figures, because prices change and depend on where you live. Fill in your own.

## What costs exist

You cannot weigh cloud against local until every cost is on the table, including the ones that are not on an invoice. Fill in your own figures:

| Cost | What it is | One-off or ongoing | Your figure |
|---|---|---|---|
| **Orchestrator subscription** | Claude with [Claude Code](https://github.com/anthropics/claude-code), on a plan that allows heavy daily use | Monthly | |
| **Builder subscriptions** | Cloud options for the builder slot, for example [Cursor](https://cursor.com/cli) (with [Grok](https://x.ai)) and Codex. A local model in the builder slot has no subscription | Monthly | |
| **Reviewer subscription** | For example Gemini | Monthly | |
| **Extra usage** | Paid credits when a plan runs out mid-week | When it happens | |
| **Orchestrator host** | An always-on Mac (a Mac mini, or one you own) | One-off | |
| **Local AI hardware** | GPU boxes, high-memory Macs | One-off | |
| **Build and test machines** | Machines for builds, local models and full test runs (for example Mac Studios), and a Linux machine | One-off | |
| **Electricity** | Machines running all night, plus cooling | Monthly | |
| **UPS** | Battery backup for the host and the network | One-off, plus battery replacement | |
| **Network** | Switch, cables, router with address reservations | One-off | |
| **Remote access** | Remote KVM; a private network service | One-off, maybe monthly | |
| **Backups** | NAS and its drives | One-off, plus drive replacement | |
| **CI minutes** | GitHub Actions or similar, if beyond the free allowance | Monthly | |
| **Your time** | Setup, daily decisions, fixing what breaks | Ongoing | |

Your time is the cost people forget. Expect the first week to take real effort, and a few minutes a day after that for decisions and approvals.

## How to start cheap

Money spent on hardware before you know which jobs you will run locally is often money spent on the wrong hardware. Starting with what you have shows you where the real bottleneck is:

1. **Use what you have.** A Mac you already own, set to never sleep, is a fine first orchestrator host.
2. **Buy one orchestrator plan plus one other tool that can build** (Codex CLI or Cursor's agent CLI). It builds; a separate, read-only Claude run reviews, so builder and reviewer still come from different families. Set `MIN_REVIEWERS=1` (one review instead of two) and `TEST_HOSTS="local"` (full test runs on the same Mac) in `~/office/lab.env`. That is Tier 1 in the [README](../README.md).
3. **Try free local models before new hardware.** Run a small model on the Mac you have, with [Ollama](https://github.com/ollama/ollama) or [LM Studio](https://lmstudio.ai), to learn which jobs you would move local.
4. **Use GitHub CI as your Linux test machine** until you need faster feedback.
5. **Buy hardware for a job you already run,** not for a job you might run. The first buy is usually a dedicated always-on host, then one GPU box for a local builder or reviewer.

## When local hardware pays off

A GPU box that runs one job a day is an expensive ornament. One that reviews every change around the clock does work you would otherwise pay for in quota or extra credits, every hour of every day. So the rule of thumb is:

> **Local hardware pays off when it runs all night.**

That is why the lab has an idle alarm: an idle machine is a cost with no return. To check the sums for yourself, compare:

| | Your figure |
|---|---|
| Hardware cost, spread over the months you expect to use it | |
| Plus electricity per month | |
| **Total local cost per month** | |
| Quota or credits the local work replaces per month | |
| Subscriptions you could drop or downgrade | |
| **Total cloud cost avoided per month** | |

If the second total is bigger, local pays. If it is not, either keep the machine busier or do not buy it yet.

> **Your choice:** ownership, IP protection and privacy may make local worth it for some work even when the sums are close. Decide which matters more to you, and say so in the standing brief so the orchestrator routes work the same way.

## Quota pacing as a cost tool

Running out of a subscription early has two costs: paid extra credits, or a worker that sits out the rest of the week. Pacing avoids both by spending each allowance evenly, by giving each job the cheapest model that can do it well, and by sending steady work to local machines. In practice:

- **Spread each allowance evenly.** About 13 to 14% of a weekly allowance a day uses it all by the end of the week without running out early. The owner paces Gemini this way.
- **Let the orchestrator think and others type.** Claude spends its quota on planning and checking, not bulk coding, which goes to the builders.
- **Use the fast model by default and the strongest only for the hardest jobs.** A typo fix does not need the top model.
- **Fill slots locally where the model holds up.** Every test run happens on your own machines, and any builder or reviewer slot a local model fills costs no tokens.
- **Keep changes small.** A change that goes round in circles spends builder and reviewer quota on every round, so the size rule in [04 · Pipeline](04-pipeline.md) is a cost rule too.
- **Track cost per closed check.** Rounds per merged slice and quota spent per booked check show thrashing days before the weekly bill does (see [05 · Operations](05-operations.md#count-goals-reached-not-machines-busy)).
- **Watch for waste:** duplicate runs, stale reviews still in a queue, and builders re-running work a later round replaces. Each one spends quota or machine time for nothing.

Next: [11 · Security for local AI](11-security-local-ai.md)
