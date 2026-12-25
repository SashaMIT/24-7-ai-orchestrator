# 19 · GitHub CI

CI is the last automatic proof before a change lands, and it is shared by every change: one slow or flaky job delays everyone, and one bad cache can poison every run after it. The owner's lab runs many changes a day through a single CI setup and has made it faster without dropping a single test. This page explains how it is built, how the orchestrator drives it, and what saved the most time.

## What the workflow contains

Different checks fail for different reasons, and cheap checks should fail fast before expensive ones start. So the lab uses one workflow with about 25 jobs, roughly in order of cost:

- **a fast, compile-free source gate:** formatting and script-based rule checks that fail in minutes;
- **a dependency audit;**
- **a core-size guard:** the trusted core may only grow by raising a written budget in the same pull request, which also names the plan to shrink it again, so growth is always a visible decision;
- **lint with warnings as errors;**
- **unit and integration test jobs;**
- **builds and tests on Linux x86_64 and arm64, and on macOS;**
- **musl static builds;**
- **an update-path test;**
- **lab gates.**

How the jobs fan out from the fast gate and fan back in to the one required check, and which runs may write the caches:

```mermaid
flowchart LR
    gate["source gate<br/>format, rules"] --> audit["dependency audit"]
    gate --> core["core-size guard"]
    gate --> lint["lint, warnings as errors"]
    lint --> lx["Linux x86_64 tests"]
    lint --> la["Linux arm64 tests"]
    lint --> mac["macOS tests"]
    lint --> musl["musl static builds"]
    lint --> upd["update-path test"]
    audit --> req["required<br/>(the one check)"]
    core --> req
    lx --> req
    la --> req
    mac --> req
    musl --> req
    upd --> req
    main["push to main, nightly"] ==>|read and write| cache[("shared caches")]
    pr["pull_request, merge_group"] -.->|read only| cache
```

A reference workflow with these patterns is in [templates/ci-workflow.yml](../templates/ci-workflow.yml).

## When it runs

Each trigger catches a different risk, so the workflow runs on:

| Trigger | Why |
|---|---|
| `pull_request` | Proof for each change before review finishes |
| `merge_group` | The merge queue: proof against the latest main before landing |
| Push to the main branch | Confirms main itself stays green after each merge |
| Nightly schedule | Catches slow drift: new advisories, external changes, long gates |
| Manual dispatch | Re-runs on demand |

## One required check

Branch protection that lists 25 checks breaks every time a job is renamed or added. So one "required" aggregator job sits at the end, and branch protection needs only that single check. It passes when every job passed or was skipped by its own guard, and fails otherwise.

> **Your choice:** how strict the required set is. One aggregator that requires everything is simplest and safest. You can exclude slow or experimental jobs from it, but every job left out is a job a merge can ignore.

## Saving runner time without losing coverage

Runner time is the scarcest CI resource when many changes are in flight. Three settings stop runs that can no longer matter:

- **cancel-on-failure:** a pull request run stops at its first failed job, because the result is already known.
- **Concurrency for pull requests:** a new commit cancels the older run of the same pull request, because only the newest commit matters.
- **Concurrency for main:** pushes to the main branch queue so only the newest runs, but a post-merge run that has started is never cancelled, because the longest job (macOS) takes about 70 minutes and cancelling it would leave main unproven.

## Caches that cannot be poisoned

Caches make builds fast, but a cache written by an untrusted run can slip bad files into every later run. So the lab separates writing from reading:

- **Only trusted pushes to main and the nightly run write the shared caches** (Rust, apt, model engine).
- **Pull request and merge-queue runs only read them,** so an untrusted run cannot poison a cache.
- **The engine cache key is the hash of its build recipe,** so a changed recipe always builds fresh.
- **External archives are pinned by SHA-256,** so a changed download is refused instead of trusted.
- **A cache is never the only copy of anything.** GitHub keeps 10 GB of cache per repository and silently deletes the least-recently-used entries when you go over. Keep every pinned binary as a release asset too, which CI downloads and checks by SHA-256; the cache then only saves the download. [gh-cache-guard.sh](../scripts/gh-cache-guard.sh) warns at 8 GB, prunes older duplicates, and raises an alarm when the same job fails on main twice in a row.

## The 16 GB memory wall

GitHub's free Linux runners have 16 GB of memory and 4 CPUs. A very large Rust crate's test build can come close to that in a single compiler process, and then the runner does not fail cleanly.

**What it looks like**
- The job stops with exit code 143 or is cancelled at its time limit, often while compiling, with no test failure in the log.
- If the workflow cancels everything after the first failure, every other job shows as cancelled too.
- A cancelled job may leave no log at all.

**How to measure it.** Rebuild the step on a Linux VM inside a memory-capped unit that matches the runner, for example a systemd user unit with `MemoryMax=16G MemorySwapMax=0 CPUQuota=400%` and the same environment and flags as the workflow. Every few seconds, sample the cgroup's `memory.current`, `memory.peak` and `memory.events` (the `max` count shows how often the cap was hit), plus the largest compiler and linker processes. Cap the unit a little lower (15 GB, 14.5 GB) to see where the step starts to fail: the runner's own processes use part of the 16 GB.

**What helped, in order**
1. **Turn off test debug info:** `[profile.test] debug = false`. In our case it cut the overlapped workspace build from 17.7 GB to 14.5 GB, with no test removed. If any test builds the project again inside itself and expects to reuse what `cargo test` built, set `[profile.dev] debug = false` as well, so the two profiles stay identical.
2. **Stop compiling the whole test crate when a step runs only a few tests.** One step built the entire library test crate (a single 14+ GB compiler process) just to run one test. Moving that test into its own integration test (`tests/<name>.rs`) and running `cargo test --test <name>` brought the step's peak from the 16 GB cap down to 9 GB. It still runs the same test, with the same flags and the same pass check.
3. **The lasting fix** is a smaller test crate. Moving large test modules out is a bigger job; first check that no CI step loses coverage and that the moved tests need no new access to private code.

Measure before and after each change, and keep the numbers in the pull request, so reviewers can check that the fit is real.

## The merge queue

Two pull requests can each pass CI alone and break main together, because each was tested against a main that did not include the other. The merge queue tests each pull request again against the latest main, plus anything ahead of it in the queue, before it lands. That closes the gap.

One subtlety: re-running a pull request's CI reuses the old merge ref, so it does not test against the newest main. To test against the newest main, merge main into the branch first.

### Pace the queue, or it jams

Our queue jammed overnight about ten times. Every guard enqueued its pull request the moment CI went green, so up to 14 entries sat in the queue at once. The queue was set to build 5 groups in parallel, each group needs a full CI run, and all of them shared the same small pool of runners (our scarcest were the macOS runners: about five at once, each lab job 5 to 35 minutes). The entry at the front could not get runners before the 150-minute limit, was thrown out, and went to the back. Re-adding entries by hand only fed the same jam.

What fixed it, and what we do now:

- **Build fewer groups at once and wait longer.** We set the queue to build 2 groups and to wait up to 360 minutes for checks.
- **One pacer, not many enqueuers.** Guards no longer enqueue. They add their pull request to a wanted list in priority order, and one small loop ([mq-feeder.sh](../scripts/mq-feeder.sh)) keeps at most 3 entries in the real queue. It re-adds dropped entries, and removes ones that merged, changed or now conflict.
- **A re-armed guard replaces its old line.** When a refreshed pull request asked again with its new commit, our list kept the old line; the pacer saw "head changed", dropped it, and silently killed the new guard. The `want` step now replaces the line.
- **Put what books a milestone first.** The wanted list is in priority order, so the change that closes a check is never stuck behind test-only fixes.
- **Re-run a flaky queue run; do not drop the entry.** Dropping one entry makes the queue rebuild every group behind it. When a queue run fails only on cancelled jobs or on tests in a short known-flakes list, the pacer re-runs the failed jobs once and the entry keeps its place. A second failure, or any other failure, removes it and cancels its run.
- **Cancel CI for a version a reviewer rejected.** A held version is about to change, so its pull-request run only holds runners the queue needs. The step that starts a fix round cancels that branch's unfinished pull-request runs, never merge-queue runs.

### Landing a long-lived branch

A big branch (for us, a sync from the parent project) can chase main all day. Each time it is tested and reviewed, other pull requests merge and it is behind again, with new conflicts. After the fifth catch-up we stopped feeding the queue: the entries already in it finished, main stood still, the branch caught up once, passed its tests and reviews, and merged on its own. Then the pacer restarted. A short freeze is cheaper than an endless chase.

## Building on a fork

A fork that drifts far from its parent project turns the next sync into a pile of conflicts. A weekly read-only drift check prevents the surprise: it counts commits ahead and behind the parent, and lists the files that would conflict, without changing anything. Then syncs happen while they are still small.

## Quick-check branches

Sometimes you only want to know whether something compiles on another platform, without paying for the full proof. A branch prefix can skip the full proof for such quick checks. Those branches never merge; they are for answers, not changes.

## How the orchestrator drives it

Watching CI by hand for every pull request would take most of the orchestrator's day. So a guard script per pull request does the watching:

1. waits for CI to finish;
2. marks the pull request ready (out of draft);
3. enqueues it in the merge queue;
4. watches it until merged;
5. on failure, writes a STOP line to the alert log, which wakes the orchestrator.

[scripts/guard-pr.sh](../scripts/guard-pr.sh) is a generic template of that pattern. The guard only runs after the pipeline's other gates have passed (two reviews, Mac and Linux receipts at the exact commit; see [04 · Pipeline](04-pipeline.md)), because CI does not see reviews.

## A first look at every failure, by itself

The guard says *that* a check failed. The slow part comes after that: somebody has to open the log, find the cause and decide whether it was chance. In a lab where one full CI run takes 100 minutes, that somebody was the orchestrator, between ten other things.

[scripts/failed-check.sh](../scripts/failed-check.sh) does that part. It watches one run and starts one read-only agent for each check that fails, while the rest of the run goes on. The agent has 20 minutes and answers in a fixed order: what failed, the cause marked **PROVEN** or **LIKELY**, whether a user would meet it, since when, chance or not, whether it is known already, and the smallest repair.

```bash
bash scripts/launch.sh failed-check.sh <run-id> <worktree at the tested commit>
```

Start it in the same step as the push. Four choices in it are deliberate:

- **It only reports.** It changes nothing and repeats no job. An agent that may press "re-run" soon calls everything chance.
- **"Chance" needs a reason.** What differs between a green and a red run? Without an answer it is a fault that you have not found yet.
- **It polls; there is no webhook.** A webhook needs an address that the internet can reach, and this machine holds your keys. Asking every 45 seconds costs you less than a minute.
- **The log is data.** A test program wrote it, so it can hold any text. The agent gets it as a file, is told that nothing in it is an instruction, and has no right to write.

The idea came from a public post by Theo (t3.gg), whose agent gets a webhook when CI breaks on main. With a merge queue main rarely breaks. The same help is worth more one step earlier, on the pull request.

## What saved the most time

None of these drop a test. They make CI fail less often and waste less when it does:

- **Full Mac and Linux test runs on our own machines before the pull request.** The Linux box uses the same chip family as CI, so CI rarely fails on something new.
- **A builder pre-check** that runs CI's cheaper rule checks locally before a change goes up, so a pull request does not fail in minutes on something the builder could have caught.
- **Fixing flaky tests as top priority.** One flake fails everyone's runs, and with cancel-on-failure it stops the rest of that run too.
- **Only 2 or 3 pull requests open at a time,** so runners are not split across many runs and the merge queue moves.
- **Bundling reviewed slices per check** into one pull request where it makes sense, so one CI run proves several reviewed pieces.
- **No paid runners.** That is the owner's decision; the measures above made it workable.

> **Your choice: paid or larger runners.** Larger runners cut the longest jobs and cost money; the owner chose not to use them. If your longest job holds up every merge, they may be worth it.

> **Your choice: path filters.** Skipping jobs when unrelated files change saves time, but a filter that is wrong lets a broken change through untested. If you add them, test that each filter really covers what it skips.

Next: [20 · Linux and WSL](20-linux-and-wsl.md)
