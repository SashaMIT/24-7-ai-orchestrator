# Scripts

Small bash scripts the orchestrator runs. Each reads its settings from `~/office/lab.env` (start from [templates/lab.env](../templates/lab.env)), is called as `bash scripts/<name>.sh`, and writes one plain line to the alert log when it ends, so the orchestrator always hears about every outcome. Each file opens with its usage. Adapt paths and hosts before use.

| Script | What it does |
|---|---|
| [run-build.sh](run-build.sh) | Starts one builder (cloud or local) on one spec, in its own git worktree, with a time cap |
| [on-round-done.sh](on-round-done.sh) | When a build round ends with committed work, starts the reviews from other AI families and the full test runs at that exact commit |
| [run-review.sh](run-review.sh) | Sends one brief to one reviewer, never from the office folder, and writes exactly one verdict line |
| [receipt-remote.sh](receipt-remote.sh) | Runs the full test suite for one exact commit on a test machine (or locally) and records the result; kills anything a test leaves behind so a run always ends |
| [guard-pr.sh](guard-pr.sh) | Walks one pull request from green CI to merged, stopping on any failure |
| [failed-check.sh](failed-check.sh) | Watches one CI run and gives every check that fails a first look by a read-only agent, within a minute and while the run goes on: cause, proven or likely, chance or not, known already (chapter 19) |
| [push-branch.sh](push-branch.sh) | The one way anything is published: refuses protected, private and held branches, uncommitted changes, wrong authors and private words; can then open or update the pull request and start the reviews with a focus question |
| [private-words.sh](private-words.sh) | The one list of what must never leave the lab, read by push-branch.sh and run-review.sh |
| [goals-table.py](goals-table.py) | One table of what the installed product does, per goal and system. Closes a goal only when every system passes at one commit on main, and says when a closed goal opens again (chapter 22) |
| [heartbeat-check.sh](heartbeat-check.sh) | One pass over the lab: prints an ACTION line for anything idle, stuck, down or low on disk |
| [alert-watch.sh](alert-watch.sh) | Wakes the orchestrator for new alert lines (urgent ones at once, routine ones batched up to 15 minutes), and never loses one |
| [finding-watch.sh](finding-watch.sh) | Rings when a worker writes a finding into its note, while the worker goes on, so a known cause does not wait for the end of a job |
| [idle-alarm.sh](idle-alarm.sh) | Checks every minute for idle workers and wakes the orchestrator if one stays idle |
| [disk-guard.sh](disk-guard.sh) | Keeps free space above a floor by removing build outputs, never repositories or folders in use |
| [prepush-check.sh](prepush-check.sh) | Sends the orchestrator's own hand change (a fix, a merge resolution) to a reviewer before it is pushed, so no path skips the reviewer |
| [design-preflight.sh](design-preflight.sh) | Before a build, gets a checked best implementation from a different-family reviewer and writes a ready-to-build spec |
| [queue-lock.sh](queue-lock.sh) | Runs a command while holding a named lock, so heavy jobs never pile onto one machine; a hold flag pauses a machine's queue and a cleanup can jump it |
| [place-lock.sh](place-lock.sh) | The same for a machine that can carry several jobs: N places, never two for one work folder, and a dead job frees its place by itself; `--status` shows who holds what and who waits |
| [remote-build.sh](remote-build.sh) | Runs a build or test of a work folder on a bigger machine: waits first, then copies by content, never aims at an unchecked folder, never builds locally in silence |
| [with-owner.pl](with-owner.pl) | Put it in front of any command you start on another machine: when the run is over, too long, or its caller is gone, everything it started ends too |
| [stale-procs.py](stale-procs.py) | Every 10 minutes: finds test programs on every test machine that nobody waits for any more, ends them, and writes down how many processor hours they burned |
| [lab-ctl.sh](lab-ctl.sh) | The small routine actions the orchestrator takes overnight without approval prompts: pause a lane, git in a worktree, tidy worktrees, probe a host, pull a PR from the merge queue |
| [mq-feeder.sh](mq-feeder.sh) | Paces the merge queue: guards add their pull request to a wanted list, and one loop keeps only a few in the real queue so the front always gets runners |
| [launch.sh](launch.sh) | Starts a long job (build, review, receipt, PR watcher) detached, so it survives a session restart and never blocks a turn |
| [test-strength-guard.sh](test-strength-guard.sh) | Runs on a builder's change before the push: stops when test or policy files lose more assertions than they gain, and format-checks every touched Rust workspace (chapter 21) |
| [repeat-findings.py](repeat-findings.py) | Lists finding phrases that recur across a week of review reports, so the repeated ones become tools instead of reviewer work (chapter 21) |
| [measure-rule.py](measure-rule.py) | Measures whether a process rule changes the first-review pass rate, from your alert log (chapter 21) |
| [gh-cache-guard.sh](gh-cache-guard.sh) | Hourly: warns before the GitHub Actions cache reaches its 10 GB limit, prunes older duplicate entries, and raises an alarm when the same CI job fails on two pushes to main in a row |
| [flow-check.sh](flow-check.sh) | Runs from the heartbeat: checks that work flows, not just that machines are busy. Cancels stale merge-queue runs; flags idle self-hosted runners with waiting jobs, a merge queue below its size, no merge for hours, and full build slots |
| [account-pacer.sh](account-pacer.sh) | Runs a CLI AI tool on whichever of several subscription accounts can best afford the call (allowance left per hour until its own reset), so every account is used up evenly and none expires unused |
| [swap-script.sh](swap-script.sh) | Changes a script that may be running: edit a copy, syntax-check it, move it over the old name. Never edit a running script in place |
| [ssh-masters.sh](ssh-masters.sh) | Keeps one open SSH connection per build machine from the orchestrator's shell, so builder tools that are barred from the local network can still compile there |
| [unit-feeder.sh](unit-feeder.sh) | Keeps a floor of builders busy from a short ready list, so slots never sit empty waiting for a review to come back |

- **space-keeper.sh**: background keeper for every lab machine: cleans old build output on remote hosts, shrinks a WSL disk when Windows runs low, runs the daily worktree archive.

## Tests

`python3 -m unittest discover -s scripts/tests` tests place-lock.sh, remote-build.sh, push-branch.sh, goals-table.py, stale-procs.py, failed-check.sh and finding-watch.sh. It needs no packages, no network and no second machine: ssh and gh are replaced by small stand-ins. These stand-ins run real commands on the machine you test on, so set a process limit first (`ulimit -u`) and do not run the tests in an unwatched loop ([why](../docs/07-lessons.md#a-test-of-our-own-tool-filled-the-process-table)). Run it after you adapt one of them.
