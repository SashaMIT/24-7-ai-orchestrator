# 05 · Operations

A lab that needs you watching it is not a 24/7 lab. Most lost hours in the owner's lab came from something that ended quietly and nobody noticed. The operating rhythm below fixes that: everything that ends writes one line, alarms wake the orchestrator on that line, a heartbeat catches whatever the alarms miss, and locks stop machines from doing two heavy things at once.

## The wake-up loop

The orchestrator cannot act on what it does not see, so every path into the lab ends in a wake-up. The loop:

```mermaid
flowchart LR
    job["Any job ends<br/>build, review, receipt"] -->|"one 'ended:' line"| log[("alerts.log")]
    hb["Heartbeat<br/>every 15 min"] -->|ACTION lines| orch
    log --> aw["alert-watch.sh<br/>exits on a new line"] -->|wakes| orch["Orchestrator"]
    idle["idle-alarm.sh<br/>exits when a worker idles"] -->|wakes| orch
    orch --> act["1. Read new lines<br/>2. Check results<br/>3. Start next jobs<br/>4. Re-arm alarms<br/>5. Report"]
```

The same loop in time order, for one job:

```mermaid
sequenceDiagram
    participant W as Worker (detached job)
    participant L as alerts.log
    participant A as alert-watch.sh (background task)
    participant P as state/alerts.handled
    participant O as Orchestrator session
    participant H as heartbeat-check.sh (every 15 min)
    W->>L: append "ended: BUILD feature-x-r2 ... DONE"
    A->>P: read last delivered line
    A->>L: new lines after it?
    A->>O: print the new lines and exit (wakes the session)
    A->>P: record the last line delivered
    O->>W: start the next detached job (reviews, receipts)
    O->>A: re-arm alert-watch.sh in the same turn
    H-->>O: ACTION lines for anything the alarms missed
```

## The ended line

Some AI tools refuse a job quietly. In the owner's lab a cloud reviewer silently refused every brief that contained a private file path, and three reviews never ran. A job that ends without saying so is invisible. So every job writes exactly one line to `~/office/alerts.log` when it finishes, whatever happened, in one fixed shape (time, `ended:`, kind, name, result, details) that scripts can match:

```
03:14 ended: BUILD login-r2 cursor DONE commits=2 uncommitted=0 exit=0
03:41 ended: VERDICT login-r2 gemini PASS
03:52 ended: VERDICT login-r2 deepseek HOLD (1, M1 missed caller in auth.py)
04:30 ended: RECEIPT login-r2 STUDIO_1_HOST GREEN pass=3912 fail=0 exit=0 commit=4be1c0a9
04:31 ended: VERDICT docs-r1 gemini REFUSED (brief contains a private path)
```

The line is only useful if it is trustworthy, so:

- **Every outcome writes a line, including REFUSED,** so a refusal is as visible as a pass.
- **Watchers match the wrapper's exact end line, never a loose word.** Builders print their work into their logs, and that work can contain words like "ended" or "VERDICT: PASS".
- **Verdicts come from the last line of a review,** because reviewers often echo the prompt, which itself contains "VERDICT: PASS".

## The heartbeat and ACTION lines

Alarms catch events, but some problems are not events: a worker that never started, an alarm that died, a disk filling slowly. The heartbeat finds those. [scripts/heartbeat-check.sh](../scripts/heartbeat-check.sh) runs every 15 minutes, looks at pid files, alarms, disk space and the alert log, and prints nothing when all is well and one ACTION line per problem:

```
ACTION idle-worker: deepseek has no running job
ACTION alarm-down: idle-alarm is not running
ACTION stuck-job: codex__search-r3 log unchanged for over 45 min
ACTION stalled-job: deepseek__review-r2 still writing but no new step for 95 min (a retry loop?)
ACTION looping-job: codex__build-r4 repeats one line 37 times in its last 200: retry N: connection refused
ACTION dead-job: cursor__login-r2 (pid 4412 gone, no ended line?)
ACTION disk-low: 23 GB free (floor 40)
ACTION unhandled-alerts: 3 lines not yet delivered
ACTION main-ci-red: latest main run is failure
```

A quiet log is not the only sign of a stuck job. A job stuck in a retry loop keeps writing, so its log never goes quiet. The heartbeat therefore also tracks progress: it counts the lines that mark a finished or started step (`exit=`, `=== `, `BUILD:`, `VERDICT:`, `test result:`, and each finished test, so one long test group is not mistaken for a stall; set your own with `STEP_MARK`) and flags a job whose count has not moved for `STALL_MIN` minutes, and it flags one line (numbers ignored) repeating `REPEAT_MAX` times in the last 200. This idea came from a reader, Aakash ([@aakashH242](https://x.com/aakashH242)).

The orchestrator treats every ACTION line as a task for this turn, not a note. Restarting a missing alarm comes first, because without it the next event wakes nobody.

A heartbeat that cries wolf gets ignored, and one that misses things gives false comfort. So teach it about your lab over time:

- **Keep jobs that wait by design off the stuck list.** PR watchers (`guard__pr-<n>`) are skipped automatically; add any other by-design waiter to `SKIP_STUCK` in `lab.env`, or every heartbeat flags it as stuck.
- **Start long jobs detached with [scripts/launch.sh](../scripts/launch.sh),** so a six-hour build or a ten-hour PR watcher survives a session restart and never blocks a turn. Each launched script writes its own pid file and ended line.
- **Teach it your outside guards.** `GUARD_CHECK_CMDS` in `lab.env` lists commands that must pass (a heat guard running, a clock cap set); each failure is an `ACTION guard-down` line. See [16 · Heat and power](16-heat-and-power.md#checks-the-scripts-can-run).
- **Count only jobs that really run.** A job waiting in a queue for a lock is not busy.
- **Keep a pointer to the last alert handled,** so a burst of alerts is never half-read. The heartbeat compares the log length with the pointer.

## Alarms

The heartbeat alone would leave up to 15 minutes between a job ending and the next one starting, every time. Alarms close that gap. They are small scripts that wait, then exit; [Claude Code](https://github.com/anthropics/claude-code) tells the session when a background command exits, so the exit wakes the orchestrator.

| Alarm | Exits when | Script |
|---|---|---|
| Alert watcher | `alerts.log` has lines after the pointer in `state/alerts.handled` | [alert-watch.sh](../scripts/alert-watch.sh) |
| Idle alarm | A worker family has been idle for a few minutes, or the disk is low | [idle-alarm.sh](../scripts/idle-alarm.sh) |

Each of these rules cost the owner a night to learn:

- **Start alarms with the background-task feature,** never `&`, `nohup` or `disown`. A detached alarm exits and wakes nobody.
- **Re-arm the alarm that fired, in the same turn,** as the first thing after reading its output.
- **Check all alarms with one command** that restarts only the missing ones, which avoids duplicates and forgotten restarts.

The alert watcher keeps a pointer, `state/alerts.handled`: the number of the last line it delivered. A fresh watcher starts from the pointer, not from the end of the log, so a job that ends in the seconds between one watcher exiting and the next being armed is delivered at once rather than lost. The heartbeat compares the log with the pointer and reports `unhandled-alerts` only when lines arrived with no watcher running.

## Session lifecycle: surviving compaction

A single session cannot hold weeks of work in its context. As the context fills, Claude Code compacts it: older turns are summarised and details drop out. In the owner's lab the orchestrator's session was compacted several times during long runs, and it kept working because its state lives in files, not in chat: the standing brief, `NEXT-UP.md`, `LESSONS.md`, memory notes and the alert log. Anything that lives only in the conversation will eventually be lost.

Watch for the symptoms of drift after a compaction:

- it asks a question you already answered, or forgets a standing permission;
- it breaks a rule from the standing brief (for example, it skips reading a diff, or a quota cap);
- it loses track of a stack, a running job or a pending decision;
- it reports a job as running that ended, or the reverse.

Keep two handoff files current so any session can pick up in a minute ([templates/STATE.md](../templates/STATE.md) and [templates/NEXT-UP.md](../templates/NEXT-UP.md)). Between them they hold:

- running jobs and where their logs are;
- open pull requests, their heads, and which pieces stack on which;
- decisions pending with the owner, and standing permissions with dates;
- each subscription's quota used this week;
- the alert pointer (`state/alerts.handled`).

When you see drift, or before a long unattended stretch, start a fresh session at a quiet point (no merge in flight, alarms just re-armed). Its first message: "Read STANDING-BRIEF.md, STATE.md, NEXT-UP.md and LESSONS.md; run heartbeat-check.sh; re-arm the alarms; tell me what you think is running." Compare its answer with the heartbeat before letting it act.

> **Your choice:** how often to start fresh. The lab watches for the symptoms rather than using a fixed schedule. If you cannot watch, a fresh session at a planned quiet point each day is the cautious option.

## The idle alarm

Idle machines are wasted money, and a finished job that nobody follows up is the most common way a lab goes quiet at night. The idle alarm runs the heartbeat check every minute and exits when any worker family has been idle for longer than a grace period. When it fires, the orchestrator assigns work within minutes: the next piece in the plan, a review that is waiting, or a useful background job. Two habits make it work:

- **When one input is blocked, start everything that does not need it.** A stalled source is not a reason to idle the rest.
- **Queue every DONE's next step in the same turn,** even if that step has to wait for something else.

> **Your choice:** the owner uses a 5-minute grace period (`GRACE_MIN`). Shorter catches idle time sooner but wakes the orchestrator more often for gaps that would have filled themselves; longer saves quota but wastes machine time.

## The queue with a lock

Two heavy jobs on one machine give false failures, and duplicate runs waste hours. In the owner's lab several watchers once started runs in the same minute, and three copies of one test run hit a machine at once. A lock per machine makes heavy jobs queue instead. [scripts/queue-lock.sh](../scripts/queue-lock.sh) wraps any command:

```bash
bash scripts/queue-lock.sh GPU_HOST ./my-long-model-job.sh
```

[receipt-remote.sh](../scripts/receipt-remote.sh) and [run-review.sh](../scripts/run-review.sh) (for local endpoints) already take their machine's lock themselves, so do not wrap them again under the same name. Local model jobs and test runs on the same machine share one lock name (the host name; set `<NAME>_HOST` or `OMP_HOST` to match), so a model job never overlaps a full test run there. If you choose to run a model beside test runs on a big machine (a Mac Studio can), give the model jobs their own lock name instead and protect the test run as described in [01 · Concepts](01-concepts.md#local-machines-can-code-review-or-both).

A lock that outlives its holder is worse than none: a folder-based lock once outlived the job that held it, and every chain waited on it from 3 a.m. to 8 a.m. That is why the script uses `lockf` on macOS and `flock` on Linux. These are kernel locks, released the moment the holder dies. The rest of the discipline:

- **One lock per machine,** named after the machine. A large machine that can carry several jobs gets several places instead: [place-lock.sh](../scripts/place-lock.sh) uses the same kernel locks, never gives two places to one work folder, and `--status` shows who holds each place and who waits. Use one of the two scripts per machine, not both.
- **Waiting jobs beside an idle machine mean the lock is broken,** not that the machine is too small. Compare the two at every heartbeat.
- **Wait on a process id or a lock, never on `pgrep -f <name>`.** A name search can match other commands that merely mention the name, including the waiting command itself. Several of the owner's waiters waited forever this way.
- **Check nothing is already running before re-running.** Kill stale copies first, then run exactly one.
- **Stop a chain's children with the chain.** Killing the parent script can leave its build or test running as an orphan, holding locks.
- **The same holds across machines.** Stopping an ssh command here does not stop what it started there. Start remote work through [with-owner.pl](../scripts/with-owner.pl), and let [stale-procs.py](../scripts/stale-procs.py) look every 10 minutes for what got through.
- **One watcher per pull request.** Two watchers for one pull request once started a full test run in the same minute, writing to one log. When re-arming a watcher, stop the old one and its background steps first.
- **Never edit a running bash script in place.** Bash reads scripts as it goes, so a running copy will read the middle of the new text. Write a new file and `mv` it over the old one.

## Pruning stale reviews

A local model on one machine is a single lane: one job at a time, in order, whether it is building or reviewing. When a builder finishes round 3, a round 2 review still in that queue is pointless, but it will still run and delay round 3. In the owner's lab, twelve stale reviews once backed up on one lane and current reviews waited hours. So:

- **Remove the old round's queued review in the same turn a new round replaces it.** With the template scripts, `touch ~/office/superseded/<old-round-name>` and the review skips itself when its turn comes, or stop its waiting process.
- **Prune at every new round,** not in batches.
- **After one full review passes, review later rounds as a delta** (`git diff <passed head> <new head>`), because large whole-branch reviews time out on local models.

## Disk guard

<p align="center"><img src="../images/disk-guard.svg" alt="Flow of the disk guard launch agent running every 15 minutes outside Claude Code, checking free space against the floor and skipping .git repos and active folders before removing build outputs." width="760"></p>

Build folders fill disks fast. Each worktree with a build can take many gigabytes, and the owner's orchestrator host once got down to a few hundred megabytes free. A full disk breaks builds in confusing ways and makes test runs pass with zero tests.

[scripts/disk-guard.sh](../scripts/disk-guard.sh) runs every 15 minutes from a launch agent, outside the Claude session, so it never waits on an approval prompt. Below a floor it prints an ACTION line; in clean mode it removes regenerable build folders that match a pattern, largest first, until the floor is met. It is careful in two ways, each learned from a mistake:

- It **skips** any folder written to in the last 15 minutes, and any folder a process has open or is working in, because build tools often run without naming their folder on the command line.
- It **never** touches a folder that contains a `.git` directory, because a repository's main folder holds the history of every worktree linked to it.

The guard is a safety net, not the plan. Day to day, keep the disk healthy by habit:

- Clean a builder's build folder as soon as its work is committed and checked.
- Check free space before creating a new worktree.
- Cap parallel builds on the orchestrator host, since too many at once fill the disk and slow every build.
- Never run big sorting or grouping queries on large databases on the orchestrator host; their temporary files can fill a disk in a minute.

> **Your choice:** the floor (`DISK_FLOOR_GB` in `lab.env`, 40 by default, shared by the heartbeat and the disk guard) should be larger than your biggest single build plus a margin. Report-only mode is safer to start with; switch to clean mode once you trust its folder pattern.

## Space keeper: every machine, not just the orchestrator

The disk guard only watches the host it runs on. Build and test boxes fill too, and a Windows box that builds in WSL2 is the worst case: cleaning inside Linux frees space for Linux but never gives it back to Windows, because the WSL disk file only grows. When Windows' drive fills, WSL goes read-only mid-build.

[scripts/space-keeper.sh](../scripts/space-keeper.sh) runs in the background and checks every machine you list in `lab.env` every 30 minutes. It cleans old build output on remote build hosts, shrinks the WSL disk on a Windows box when its drive runs low, and runs the daily worktree archive. Have the heartbeat raise an ACTION line when it is not running.

> **Lesson:** our Linux test box ran out of disk three times in a week, and each time the lab waited hours for a "yes" to the same proven fix. Once a cleanup has a reviewed script and the owner's standing OK, the orchestrator runs it by itself and only reports the result.

## Rotating logs, worktrees and outputs

Everything the lab writes keeps growing: the alert log, reviews, receipts, briefs, finished worktrees and their branches. Left alone they fill the disk and slow every search. Rotate them on purpose:

- **Rotate `alerts.log` only when everything in it has been delivered** (the line count equals `state/alerts.handled`): move it to an archive name, start an empty log, and write `0` to the pointer. The watcher also treats a log shorter than the pointer as rotated and starts from the top.
- **Prune finished worktrees and branches** after their pull requests merge: `git worktree remove` for clean ones, `git worktree prune` for ones already moved aside, then delete merged branches. Never remove a folder a running job names, and never a folder whose `.git` is a directory.
- **Archive reviews, receipts and briefs** older than a few weeks to the NAS, by month, rather than deleting them; they are the evidence behind booked checks.
- **Clear `running/*.dead` files** once the heartbeat has reported them and you have followed up: each one marks a job that died without its ended line, so read it before moving it to the archive.

## One settings file, no command prefixes

An allow list matches the start of a command. A call such as `TEST_CMD=... bash scripts/receipt-remote.sh` does not start with `bash scripts/`, so it would stop at an approval prompt, the one thing that must never happen at night. So every script reads its settings (REPO, CHECK_CMD, TEST_CMD, REVIEWERS, TEST_HOSTS, REPO_SLUG, model names and endpoints) from one file, `~/office/lab.env`, and per-call choices are flags (`--delta-from`, `--receipts later`, `--clean`, `--cwd`). The orchestrator always calls `bash scripts/<name>.sh ...` from the office folder, which is exactly what [templates/claude-settings.json](../templates/claude-settings.json) allows. Keys never go in `lab.env`: let it read them at run time, for example `SPARKS_KEY="$(security find-generic-password -w -s lab-sparks)"` on macOS (see [06 · Safety](06-safety.md#secrets-for-jobs-that-run-without-you)).

## Night rules

Nights are when the lab gains the most hours and loses them most easily, because nobody is there to notice. These rules keep a night productive:

- **Never run a command that might wait for an approval prompt while the owner is away.** While a prompt waits, the session takes no turns, and alarms and heartbeats queue up unanswered. This froze the owner's orchestrator for six hours one night.
- **Move, do not delete.** `mv` a folder aside instead of `rm -rf`, and leave cleanup to the disk guard.
- **Run a preflight before promising unattended work:** alarms running, guards running, heartbeat reaching the session, disk above the floor, every machine reachable.
- **Run ordinary reviews by day too.** Night-only work (long red-team or stress rounds) is fine, but a queue that stops at a fixed clock time strands work.
- **Give every wait loop a deadline.** Every "wait until this line appears" has a time limit and writes `TIMED OUT` to the alert log when it passes.

## Quota pacing

<p align="center"><img src="../images/quota-pacing.svg" alt="Side-by-side weekly usage charts contrasting an unpaced subscription that runs dry mid-week against a paced 14 percent daily share across all seven days, with the four daily pacing moves below." width="760"></p>

A subscription that runs out mid-week leaves its lane empty until the reset. Pacing spreads each weekly allowance evenly across the days:

| Weekly allowance | Daily share | Seven days |
|---|---|---|
| 100% | about 13 to 14% | the whole allowance, without running out early |

The orchestrator does it in four moves:

1. Check each CLI's usage at the start of the day and note it.
2. Route reviews to the fast model by default; use the strongest model only for the hardest reviews.
3. When a tool reaches its daily share, hold the rest of the day's work for it, or move it to another family (never to the builder's own).
4. When an account runs out early, move its work to a fallback within the hour, and note when it resets.

> **Your choice:** see the daily-share note in [01 · Concepts](01-concepts.md). A reserve for late-week emergencies is a sensible variation.

## Busy is not flowing

The idle alarm asks whether each machine is busy. That is not enough: a lab can have every machine busy and still lose hours between steps, for example test machines waiting for a slow second review, or stale merge-queue runs holding your own runners. Run [flow-check.sh](../scripts/flow-check.sh) from the heartbeat. It checks the hand-offs between steps (review to test, test to queue, queue to merge, build slots) and prints ACTION lines; stale queue runs are cancelled automatically. See the "Busy is not flowing" lesson in chapter 7.

## Keep builder slots full

Fix rounds start when a review comes back, so slow reviews quietly empty the builder slots. Run [unit-feeder.sh](../scripts/unit-feeder.sh): it starts the next unit from `ready-units.txt` whenever fewer than `BUILDER_FLOOR` builds are running. The orchestrator keeps that list stocked with units that depend on nothing unmerged, and first of all with work that connects, repairs or proves an open goal: new pieces while old ones are unconnected keep builders busy and finish nothing ([22](22-from-busy-to-done.md#1-one-owner-per-goal)). The heartbeat raises an action when the floor is missed or the list is empty, so an empty slot is found by a machine within minutes, not by the owner hours later.

## Change scripts by swapping, never in place

Bash reads a script from disk while it runs. Editing a pipeline script in place breaks every copy that is running: each one carries on at its old position in the new text. Use [swap-script.sh](../scripts/swap-script.sh): `begin` gives you a copy to edit, `commit` syntax-checks it, keeps a backup and moves it over the old name. Running copies keep the old file and finish normally.

## Compile on the big machines, and prove it

If builders run on the orchestrator machine but should compile on the test machines, three things have to hold, and each failed for us once:

1. **The route is the command itself.** A wrapper on the PATH can vanish when an agent tool restores its own saved environment. Make the compile command the wrapper, and pass everything else through to the real tool.
2. **The connection is opened by the orchestrator's shell.** Agent tools can be barred from the local network. [ssh-masters.sh](../scripts/ssh-masters.sh) keeps one connection per build machine open, and builder commands reuse its local socket.
3. **Every fallback is logged, and counted.** The wrapper writes one line each time it runs locally and why. Heartbeat check 10 counts compilers on the orchestrator and raises an action above `ORCH_COMPILER_MAX`.

[remote-build.sh](../scripts/remote-build.sh) does the remote run itself: it waits for a place, then copies the work folder by content, runs the command, and says plainly when the machine cannot be reached. It never builds locally instead. The three rules above are about getting builders to use it.

Give merge-queue jobs priority on shared machines: run extra compiles at low priority, and count queue failures for a few hours after any change that adds load.

## Count goals reached, not machines busy

Busy machines feel like progress, but a lab can run every machine all week and close nothing. In one bad week the owner's lab ran about 110 builds and closed few goals. Progress is milestones or checks closed: things that were open and are now done and proven.

The owner keeps three numbers, because each answers a different question:

| Number | Question it answers |
|---|---|
| **Overall** | How many of the goal's checks are closed, out of the total? |
| **Real-product** | How many of those were proven on the real product path, not only in a test harness or a lab copy? |
| **Release-blocking** | How many checks that block the next release are still open? |

The second number should come from a script, not from a judgment: [goals-table.py](../scripts/goals-table.py) reads the results of the tests that ran on the installed product and closes a goal only when every system passes at one commit that is on main. Why that changed our lab: [22 · From busy to done](22-from-busy-to-done.md#2-count-only-what-the-real-product-does).

Rank work by the check it will close, and report it the same way. A merged small change that closes a check beats three large ones still in review.

Two more numbers connect progress to cost and show thrashing early: **rounds per merged slice** (how many build and fix rounds each merged piece took) and **quota per closed check** (how much of each subscription went into each booked check). If either climbs for several days in a row, a change is going round in circles: split it or simplify it (see [04 · Pipeline](04-pipeline.md#the-size-rule)). The template for checks is [templates/checks-ledger.md](../templates/checks-ledger.md).

## Plain-language reports

The owner reads reports on a phone, often between other things. A report they cannot follow is a report they cannot act on, and an approval they did not understand is not really an approval. So every item in a report answers three questions, in this order:

1. **What is it?** In plain words. No check codes or PR numbers without saying what they mean.
2. **Why does it matter?** What it unlocks or protects.
3. **Where does it stand?** Done, in review, blocked (on what), or next.

For example:

> **Login fix.** What: stops users being logged out when they open a second tab. Why: it was the top support complaint. Where: built, both reviews passed, Mac and Linux tests green, in the merge queue now.

Reports are also how trust is earned, so two more rules apply:

- **Do not say something is done until every part of it is.** Check the goal's own record and list every leg before announcing it closed.
- **Take times from the clock** (`date`), never estimate them in logs.

A live dashboard can carry the same information at a glance: see [15 · Virtual Office](15-virtual-office.md). Heat and power monitoring for GPU boxes is in [16 · Heat and power](16-heat-and-power.md).

Next: [06 · Safety](06-safety.md)
