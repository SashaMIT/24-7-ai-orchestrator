# 05 · Operations

How the lab keeps running without you watching it. The short version: everything that ends writes one line, alarms wake the orchestrator on that line, a heartbeat catches whatever the alarms miss, and locks stop machines from doing two heavy things at once.

## The wake-up loop

```mermaid
flowchart LR
    job["Any job ends<br/>build, review, receipt"] -->|"one 'ended:' line"| log[("alerts.log")]
    hb["Heartbeat<br/>every 15 min"] -->|ACTION lines| orch
    log --> aw["alert-watch.sh<br/>exits on a new line"] -->|wakes| orch["Orchestrator"]
    idle["idle-alarm.sh<br/>exits when a worker idles"] -->|wakes| orch
    orch --> act["1. Read new lines<br/>2. Check results<br/>3. Start next jobs<br/>4. Re-arm alarms<br/>5. Report"]
```

## The ended line

Every job writes exactly one line to `~/office/alerts.log` when it finishes, whatever happened:

```
2026-03-12 03:14 ended: BUILD login-r2 cursor DONE commits=2 uncommitted=0 exit=0
2026-03-12 03:41 ended: VERDICT login-r2 gemini PASS
2026-03-12 03:52 ended: VERDICT login-r2 deepseek HOLD (1, M1 missed caller in auth.py)
2026-03-12 04:30 ended: RECEIPT login-r2 STUDIO_1_HOST GREEN pass=3912 fail=0 exit=0 commit=4be1c0a9
2026-03-12 04:31 ended: VERDICT docs-r1 gemini REFUSED (brief contains a private path)
```

Rules:

- **Every outcome writes a line, including REFUSED.** Some AI tools refuse a job quietly. Without a line, nobody notices for hours. In the owner's lab a cloud reviewer silently refused every brief that contained a private file path, and three reviews never ran.
- **One line, fixed shape:** time, `ended:`, kind, name, result, details. Scripts can then match it exactly.
- **Match the exact end line, never a loose word.** Builders print their work into their logs, and that work can contain words like "ended" or "VERDICT: PASS". Watch only for the wrapper's own line, and read the **last** verdict line of a review, because reviewers often echo the prompt.

## The heartbeat and ACTION lines

[scripts/heartbeat-check.sh](../scripts/heartbeat-check.sh) runs every 15 minutes. It prints nothing when all is well and one ACTION line per problem:

```
ACTION idle-worker: deepseek has no running job
ACTION alarm-down: idle-alarm is not running
ACTION stuck-job: codex__search-r3 log unchanged for 52 min
ACTION dead-job: cursor__login-r2 (pid 4412 gone, no ended line?)
ACTION disk-low: 23 GB free (floor 40)
ACTION unhandled-alerts: 3 new lines since last handled
ACTION main-ci-red: latest main run is failure
```

The orchestrator treats every ACTION line as a task for this turn, not a note. Restarting a missing alarm comes first.

Things the heartbeat should know about your lab, which you add over time:

- **Jobs that wait by design** (a watcher waiting for a merge) go on a skip list, or every heartbeat flags them as stuck.
- **Busy means really running.** A job waiting in a queue for a lock is not busy. Count only jobs that hold the machine.
- **A pointer to the last alert handled,** so a burst of alerts is never half-read. The heartbeat compares the log length with the pointer.

## Alarms

Alarms are small scripts that wait, then exit. Claude Code tells the session when a background command exits, so an exit wakes the orchestrator.

| Alarm | Exits when | Script |
|---|---|---|
| Alert watcher | A new line lands in `alerts.log` | [alert-watch.sh](../scripts/alert-watch.sh) |
| Idle alarm | A worker family has been idle for a few minutes, or the disk is low | [idle-alarm.sh](../scripts/idle-alarm.sh) |

Rules:

- **Start them with the background-task feature,** never `&`, `nohup` or `disown`. A detached alarm exits and wakes nobody.
- **Re-arm the alarm that fired, in the same turn.** Make it the first thing after reading its output.
- **One command checks all alarms** and restarts only the missing ones. That avoids duplicates and forgotten restarts.

## The idle alarm

Idle machines are wasted money. A finished job that nobody follows up is the most common way a lab goes quiet at night.

- The idle alarm runs the heartbeat check every minute and exits when any worker family has been idle for longer than a grace period (the owner uses 5 minutes).
- When it fires, the orchestrator assigns work within minutes: the next piece in the plan, a review that is waiting, or a useful background job.
- **When one input is blocked, start everything that does not need it.** A stalled source is not a reason to idle the rest.
- **Every DONE gets its next step queued in the same turn,** even if that step has to wait for something else.

## The queue with a lock

Heavy jobs (a full test suite, a local model run) must not overlap on one machine. Overlap causes false failures, and duplicate runs waste hours. In the owner's lab several watchers once started runs in the same minute, and three copies of one test run hit a machine at once.

[scripts/queue-lock.sh](../scripts/queue-lock.sh) wraps any command in a lock per machine:

```bash
scripts/queue-lock.sh GPU_HOST ./my-long-model-job.sh
```

[receipt-remote.sh](../scripts/receipt-remote.sh) and [run-review.sh](../scripts/run-review.sh) (for local endpoints) already take their machine's lock themselves, so do not wrap them again under the same name.

It uses `lockf` on macOS and `flock` on Linux. These are kernel locks: when the holder dies, the lock is released. That matters. A folder-based lock once outlived the job that held it, and every chain waited on it from 3 a.m. to 8 a.m.

Rules:

- **One lock per machine,** named after the machine.
- **Wait on a process id or a lock, never on `pgrep -f <name>`.** A name search can match other commands that merely mention the name, including the waiting command itself. Several of the owner's waiters waited forever this way.
- **Before re-running anything, check it is not already running.** Kill stale copies first, then run exactly one.
- **When replacing a chain of jobs, also stop its children.** Killing the parent script can leave its build or test process running as an orphan, holding locks.
- **Never edit a running bash script in place.** Bash reads scripts as it goes, so a running copy will read the middle of the new text. Write a new file and `mv` it over the old one.

## Pruning stale reviews

A local model reviewer on one machine is a single lane: one job at a time, in order. When a builder finishes round 3, the round 2 review still in the queue is pointless, but it will still run and delay round 3's review.

- **When a new round replaces an old one, remove the old round's queued review** in the same turn. With the template scripts: `touch ~/office/superseded/<old-round-name>`, and the review skips itself when its turn comes. Or stop its waiting process.
- **Prune at every new round,** not in batches. In the owner's lab, twelve stale reviews once backed up on one lane and current reviews waited hours.
- **After one full review passes, review later rounds as a delta** (`git diff <passed head> <new head>`). Large whole-branch reviews time out on local models.

## Disk guard

Build folders fill disks fast. Each worktree with a build can take many gigabytes, and a dozen of them fill a drive in a day. In the owner's lab the orchestrator Mac once got down to a few hundred megabytes free.

[scripts/disk-guard.sh](../scripts/disk-guard.sh) runs every 15 minutes from a launch agent (outside the Claude session, so it never waits on an approval prompt):

- Below a floor, it prints an ACTION line.
- In clean mode, it removes regenerable build folders that match a pattern, largest first, until the floor is met.
- It **skips** any folder written to in the last 15 minutes, and any folder a process has open or is working in. Build tools often run without naming their folder on the command line, so checking command lines alone is not enough.
- It **never** touches a folder that contains a `.git` directory. A repository's main folder holds the history of every worktree linked to it.

Habits that keep the disk healthy:

- Clean a builder's build folder as soon as its work is committed and checked.
- Check free space before creating a new worktree.
- Cap parallel builds on the orchestrator host. Too many at once fill the disk and make every build slower.
- Never run big sorting or grouping queries on large databases on the orchestrator host. Temporary files can fill the disk in a minute.

## Night rules

- **Never run a command that might wait for an approval prompt while the owner is away.** While a prompt waits, the session takes no turns: alarms and heartbeats queue up unanswered. This froze the owner's orchestrator for six hours one night.
- **Move, do not delete.** `mv` a folder aside instead of `rm -rf`. Leave cleanup to the disk guard.
- **Run a preflight before promising unattended work:** alarms running, guards running, heartbeat reaching the session, disk above the floor, every machine reachable.
- **Night-only work** (long red-team or stress rounds) is fine, but ordinary reviews should run by day too. A queue that stops at a fixed clock time strands work.
- **Wait loops need deadlines.** Every "wait until this line appears" has a time limit and writes `TIMED OUT` to the alert log when it passes.

## Quota pacing

Spread each frontier subscription evenly across the week.

| Weekly allowance | Daily share | Seven days |
|---|---|---|
| 100% | about 14% | about 98% |

How the orchestrator does it:

1. Check each CLI's usage at the start of the day and note it.
2. Route reviews to the fast model by default; use the strongest model only for the hardest reviews.
3. When a tool reaches its daily share, route the rest of the day's work to local models or another subscription.
4. When an account runs out early, move its work to a fallback builder within the hour, and note when it resets.

Local models carry the overflow, which is why they should never idle.

## Plain-language reports

Every report to the owner answers three questions about each item:

1. **What is it?** In plain words. No check codes or PR numbers without saying what they mean.
2. **Why does it matter?** What it unlocks or protects.
3. **Where does it stand?** Done, in review, blocked (on what), or next.

Example:

> **Login fix.** What: stops users being logged out when they open a second tab. Why: it was the top support complaint. Where: built, both reviews passed, Mac and Linux tests green, in the merge queue now.

More rules:

- **Count progress by goals closed, not by how busy the machines look.** A merged small change beats three large ones still in review.
- **Do not say something is done until every part of it is.** Check the goal's own record and list every leg before announcing it closed.
- **Take times from the clock** (`date`), never estimate them in logs.

Next: [06 · Safety](06-safety.md)
