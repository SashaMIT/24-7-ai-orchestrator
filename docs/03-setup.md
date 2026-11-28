# 03 · Setup

A lab built all at once is hard to debug, because when something fails you cannot tell which piece broke. So this guide adds one piece at a time, and each step ends with a check that proves it works before the next begins. Once step 2 is done, most steps can be a single plain-English request to Claude: "Help me do step 6 of the setup guide."

A realistic first week, at one or two steps a day, looks like this:

| Day | Steps | You end the day with |
|---|---|---|
| 1 | 1 to 4 | An always-on Mac with [Claude Code](https://github.com/anthropics/claude-code) in an office folder, reachable from your phone |
| 2 | 5 | A standing brief Claude has read and summarised back to you |
| 3 | 6 | Your first builder running one small spec |
| 4 | 6 to 8 | A reviewer from another family, and a local model if you have one |
| 5 | 9 to 11 | Test receipts, heartbeat, alarms and memory |
| 6+ | 12 | No night prompts; then let it run and add one thing at a time |

---

## Step 1. Make the Mac always on

Everything else depends on this. A Mac that sleeps misses every job that ends overnight, and one that stays off after a power cut stops the lab until someone presses the button. macOS has two power settings that fix both: never sleep, and power back on by itself.

In Terminal:

```bash
sudo pmset -a sleep 0          # never sleep
sudo pmset -a autorestart 1    # power back on by itself after a power cut
pmset -g                       # check: sleep should be 0
```

Then close the remaining gaps:

- In System Settings, let the display sleep but not the computer, and turn off anything that logs you out.
- Put the Mac and your router on a UPS (see [14 · Power](14-power.md)).
- If you travel, attach a remote KVM so you can unlock the Mac after a restart.

> **Your choice:** a laptop kept awake works while you are home; a dedicated host such as a Mac mini is better once you are not.

**Check:** leave it overnight and confirm it is still awake in the morning.

## Step 2. Install Claude Code

The orchestrator is a Claude Code session, so this is the step that gives you a manager. You can use the Claude desktop app (sign in and open a Code session) or the command-line tool:

```bash
npm install -g @anthropic-ai/claude-code
```

See Anthropic's official Claude Code documentation for the current install options. Running it 24/7 needs a plan that allows heavy daily use. The owner runs Claude Opus 5.5 at high effort, because the orchestrator's decisions are where quality is won or lost. Start the session in a new folder, `~/office` (see step 4).

**Check:** ask Claude "What folder are you in, and what can you see?"

## Step 3. Turn on Remote Control

A lab you can only reach from one desk is a lab you cannot leave. Remote Control streams the same Claude Code session to the Claude app on your phone, so you can read reports and answer questions from anywhere. Turn it on in Claude Code's settings, or ask Claude how to enable it in your version.

<p align="center"><img src="../images/photos/phone-status.jpg" alt="A status check from a phone: what every machine is doing right now." width="320"></p>
<p align="center"><em>A plain status check on the owner's phone, sent through Remote Control.</em></p>

**Check:** send "How's it going?" from your phone and see the answer arrive.

## Step 4. Create the office folder

A session can restart, and when it does, anything held only in its memory is gone. The office folder is the orchestrator's home on disk: everything it needs to remember or coordinate lives here, so a new session can pick up where the old one stopped. The layout:

```
~/office/
├── STANDING-BRIEF.md   goal, rules, what needs your yes
├── LESSONS.md          mistakes and the rule each one taught
├── alerts.log          one line per finished job; alarms watch this
├── scripts/            copied from this repo, then adapted
├── specs/              one spec per build round
├── briefs/             one brief per review
├── reviews/            reviewer outputs
├── receipts/           test-suite logs and summaries
├── logs/               builder and job logs
├── running/            one pid file per live job (the heartbeat reads these)
├── alarms/             pid files of running alarms
├── locks/              lock files for queues (one per machine)
├── superseded/         names of queued jobs a newer round replaced
├── paused/             one file per lane paused on purpose (for example after its quota share)
├── templates/          copied from this repo: the scripts read the review prompt and pre-flight here
├── STATE.md, NEXT-UP.md  running jobs, open PRs, stacks and pending decisions, for handoffs
└── state/              small state files; alerts.handled = last alert line delivered
```

Create it with:

```bash
mkdir -p ~/office/{scripts,specs,briefs,reviews,receipts,logs,running,alarms,locks,superseded,paused,state}
touch ~/office/alerts.log ~/office/LESSONS.md
cp -R YOUR_COPY_OF_THIS_REPO/scripts/. ~/office/scripts/
cp -R YOUR_COPY_OF_THIS_REPO/templates ~/office/templates
cp ~/office/templates/lab.env ~/office/lab.env        # then fill in REPO, CHECK_CMD, TEST_CMD, REPO_SLUG
cp ~/office/templates/STATE.md ~/office/templates/NEXT-UP.md ~/office/
```

Every script reads its settings from `~/office/lab.env`, so the orchestrator's commands never need `VAR=...` in front: an allow list matches the start of a command, and a prefixed command would wait for approval. [templates/lab.env](../templates/lab.env) lists every setting with its default. Keys never go in it; it reads them at run time (see [06 · Safety](06-safety.md#secrets-for-jobs-that-run-without-you)). For a one-Mac Tier 1 lab, set `TEST_HOSTS="local"` and `MIN_REVIEWERS=1`.

The scripts look for `~/office/templates/review-prompt.md` and `~/office/templates/builder-preflight.md`, and stop loudly if they are missing, because a review without its prompt is refused and a build without its checklist skips the checks that save rounds.

The office holds private notes, so keep it out of any folder a cloud AI reads. Builders work in worktrees elsewhere, never in the office:

<p align="center"><img src="../images/office-vs-worktrees.svg" alt="Two zones: the office folder for the orchestrator only, and separate git worktrees where builders work; specs go in, one ended line comes back." width="760"></p>

## Step 5. Write the standing brief

An orchestrator left alone will make choices you did not intend unless its limits are written down where it reads them every session. The standing brief is that file. Copy [templates/STANDING-BRIEF.md](../templates/STANDING-BRIEF.md) to `~/office/STANDING-BRIEF.md` and fill in:

- the goal and what "done" means;
- what Claude may do alone;
- what needs your yes, every time;
- how to report to you;
- night rules.

Then paste [templates/first-prompt.md](../templates/first-prompt.md) as your first message.

**Check:** ask Claude to summarise the brief in five lines. Fix anything it got wrong in the file, not in chat, so the fix survives restarts.

## Step 6. Add worker CLIs (you log in, not Claude)

Builders and reviewers from other AI families are what make the lab more than one AI checking itself. Each tool has a command-line version that a script can drive. You install each one and **log in yourself**, so Claude never types passwords or handles keys. These are the cloud options the owner uses; local models can fill the same builder and reviewer slots (step 7):

| Tool | Role in the owner's lab | Install (check the vendor's docs; commands change) | Log in |
|---|---|---|---|
| [Cursor](https://cursor.com/cli) agent CLI | Builder slot, model `grok-4.7-xhigh` (Grok 4.7, extra-high reasoning) | `curl https://cursor.com/install -fsS \| bash` | `cursor-agent login` |
| OpenAI [Codex CLI](https://github.com/openai/codex) | Builder slot (test fixes, smaller slices, designs) and reviewer slot. Both scripts pass the model from `CODEX_MODEL` in `lab.env` (`gpt-6-astra` here): run-build.sh with `model_reasoning_effort=xhigh` and `--sandbox workspace-write` for builds, run-review.sh with `high` (one step lower, to save quota) and `--sandbox read-only` for reviews | `npm install -g @openai/codex` | `codex login` |
| Google's [Antigravity CLI](https://antigravity.google) (`agy`), which this lab uses for Gemini 4; the [Gemini CLI](https://github.com/google-gemini/gemini-cli) is an alternative | Reviewer slot: reviews every change | `brew install --cask antigravity-cli` (or `npm install -g @google/gemini-cli`) | run it once and sign in |

Then ask Claude to adapt [scripts/run-build.sh](../scripts/run-build.sh) and [scripts/run-review.sh](../scripts/run-review.sh) for the tools you have: spec or brief in, job runs, one `ended:` line to the alert log when it finishes.

A rule that lives only in a prompt can be forgotten by the next prompt. So make "workers never push" a hard rule with a pre-push hook that refuses every push unless the orchestrator deliberately sets a flag:

```bash
cat > YOUR_REPO/.git/hooks/pre-push <<'EOF'
#!/bin/sh
# Workers never push. The orchestrator sets ORCHESTRATOR_PUSH=1 for the one push it means to make.
[ "${ORCHESTRATOR_PUSH:-}" = "1" ] || { echo "pre-push: workers never push" >&2; exit 1; }
EOF
chmod +x YOUR_REPO/.git/hooks/pre-push
```

Worktrees share the main repository's hooks, so this one file covers every builder.

**Check:** run one tiny spec ("add a comment to the README") through one builder and see its `ended: BUILD` line in `alerts.log`.

## Step 7. Add local model servers

Local models have no per-token bill, so they can build or review all night, in any slot you give them. Every engine below can speak the OpenAI-compatible API, which means any script or agent tool can use any of them by URL, and you can swap engines later without touching scripts. Pick one with [09 · Local AI engines](09-local-ai-engines.md), then start it:

| Server | Good for | Example | Endpoint |
|---|---|---|---|
| [TensorFold](https://github.com/ashhart/TensorFold) | Large models split across Apple Silicon or NVIDIA machines (what the owner uses) | See its docs for the serve command | `http://GPU_HOST:PORT/v1` |
| [vLLM](https://github.com/vllm-project/vllm) | NVIDIA GPUs, many requests | `vllm serve MODEL_NAME --host BIND_ADDRESS --port 8000 --api-key YOUR_KEY` | `http://GPU_HOST:8000/v1` |
| [llama.cpp](https://github.com/ggml-org/llama.cpp) | Any machine, GGUF models | `llama-server -m model.gguf --host BIND_ADDRESS --port 8080 --api-key YOUR_KEY` | `http://GPU_HOST:8080/v1` |
| [Ollama](https://github.com/ollama/ollama) | Easiest start | `ollama pull MODEL_NAME` then `OLLAMA_HOST=BIND_ADDRESS ollama serve` | `http://GPU_HOST:11434/v1` |
| [MLX](https://github.com/ml-explore/mlx) | Apple Silicon | `mlx_lm.server --model MODEL_NAME --host BIND_ADDRESS --port 8080` | `http://STUDIO_1_HOST:8080/v1` |

A model server answers anyone who can reach it, and a box running two jobs gets hot and gives muddled results. So:

- **Listen on your private network only.** `BIND_ADDRESS` is the machine's address on your home network or [Tailscale](https://tailscale.com). Never expose a model server to the internet.
- **Put an API key on every endpoint** (or a proxy that checks one, if the engine has no key option), and let `~/office/lab.env` read it at run time as `<NAME>_KEY` (from the Keychain or a protected file, never written in the file itself). See [11 · Security for local AI](11-security-local-ai.md).
- **One job per GPU box.** Use [scripts/queue-lock.sh](../scripts/queue-lock.sh) so jobs wait their turn.
- **Check it answers:** `curl -H "Authorization: Bearer YOUR_KEY" http://GPU_HOST:8000/v1/models`.
- **After any app or OS update, send a one-word prompt** to every endpoint. An update can change network permissions and quietly cut a tool off.

For plain reviews, [scripts/run-review.sh](../scripts/run-review.sh) sends the brief, with the diff attached, straight to `/v1/chat/completions` (kind `local-<NAME>`). Building and agent reviews need a coding agent that reads files and runs commands. The lab uses [oh-my-pi](https://github.com/can1357/oh-my-pi) (`omp`) pointed at the local endpoint: `omp -p --no-session --cwd <worktree> --model <provider>/<model> "<spec>"`, with the provider set to your endpoint as omp's docs describe. Both scripts have a `local-omp` case that runs it under the machine's lock. More in [09 · Local AI engines](09-local-ai-engines.md#driving-a-local-model-as-a-builder-or-agent-reviewer).

On a Linux model server, start the engine as a systemd service so it comes back after a restart; see [20 · Linux and WSL](20-linux-and-wsl.md).

## Step 8. Set up ssh keys

Scripts that type passwords leak them, and scripts that wait for a password stall all night. An ssh key lets the orchestrator host reach every lab machine with no prompt at all.

```bash
ssh-keygen -t ed25519 -C "orchestrator"     # once, on the orchestrator host
ssh-copy-id STUDIO_1_HOST                    # repeat for every lab machine
```

Addresses change; names do not have to. Give each machine a short name in `~/.ssh/config` so scripts use names:

```
Host STUDIO_1_HOST
    HostName <the machine's reserved address>
    User <your user on that machine>
```

**Check:** `ssh -o BatchMode=yes STUDIO_1_HOST true` returns at once with no prompt.

## Step 9. Add build and test machines

Reviews read code; only a test run proves it works. A receipt is a full test-suite run at one exact commit, on a machine other than the one the builder used. Each build and test machine needs your project's toolchain and an ssh key from the orchestrator. A large machine such as a Mac Studio can also serve a local model and run builds beside its test runs, as long as each test run gets a fresh checkout at the exact commit in its own build folder and builds are capped while it runs. Then [scripts/receipt-remote.sh](../scripts/receipt-remote.sh) copies the exact commit with `git archive` over ssh, runs the full suite, and saves a receipt: commit, host, passes, failures, time.

A few things bite on the first try:

- **macOS ssh sessions start with a low open-files limit,** so big builds fail with "Too many open files". The receipt script raises it with `ulimit -n` first.
- **`git archive` sends files, not history,** so tests that read git history fail on the copy. Run those few on a real checkout.
- **Two suites at once on one machine gave false failures** in the owner's lab, so each machine runs one full suite at a time.

**Check:** run a receipt for your current main and compare the pass count with a local run.

## Step 10. Heartbeat and alarms

An orchestrator that only acts when you message it is not running 24/7. Two things must wake it on their own: the clock, and the end of any job.

The clock is a heartbeat. Every 15 minutes it runs [scripts/heartbeat-check.sh](../scripts/heartbeat-check.sh), which prints one ACTION line per problem (idle worker, alarm down, stuck job, disk low) and nothing when all is well. Any single mechanism can fail silently, so set it up two ways, each covering the other:

1. **Inside the session:** a scheduled task in the Claude desktop app that targets this same session, or a recurring prompt such as `/loop 15m run bash scripts/heartbeat-check.sh and act on every ACTION line`.
2. **Outside the session:** a launch agent that runs the check every 15 minutes and appends any ACTION lines to `alerts.log`, which the alert watcher sees.

The launch agent, saved as `~/Library/LaunchAgents/lab.heartbeat.plist` and loaded with `launchctl load`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>lab.heartbeat</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>-c</string>
    <string>"$HOME/office/scripts/heartbeat-check.sh" --to-alerts</string></array>
  <key>StartInterval</key><integer>900</integer>
</dict></plist>
```

The disk guard runs the same way, every 15 minutes, outside the session, so cleanup never waits on an approval prompt. Launch agents start with a minimal `PATH` that leaves out Homebrew, so set it explicitly. Save as `~/Library/LaunchAgents/lab.disk-guard.plist` and load it with `launchctl load`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>lab.disk-guard</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>-c</string>
    <string>"$HOME/office/scripts/disk-guard.sh" --clean</string></array>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>StartInterval</key><integer>900</integer>
</dict></plist>
```

Add the same `EnvironmentVariables` block to the heartbeat's plist, so `gh` and other Homebrew tools are found. Leave out `--clean` until you trust the folder patterns in `lab.env`; then it only reports. On Linux, the equivalent systemd units are in [20 · Linux and WSL](20-linux-and-wsl.md).

> **Your choice:** 15 minutes balances fast reaction against waking the orchestrator (and spending its quota) for nothing. Shorter suits a lab with many short jobs; longer suits one with a few long ones. The alarms below catch job ends at once either way.

The end of a job is caught by alarms: small scripts that wait, then exit when something happens. Claude Code tells the session when a background command exits, so an exit is a wake-up.

- [scripts/alert-watch.sh](../scripts/alert-watch.sh) exits when `alerts.log` has lines the orchestrator has not seen. It prints them and records the last one in `state/alerts.handled`, and the next watcher starts from that pointer, so a job that ends while no watcher is running is delivered by the next one instead of being lost.
- [scripts/idle-alarm.sh](../scripts/idle-alarm.sh) exits when a worker family has been idle for more than a few minutes. A lane you pause on purpose (`touch ~/office/paused/<family>`, for example when its daily quota share is spent) is skipped, so it does not wake the orchestrator every few minutes.

Two rules come from hard experience, because each one cost a night:

- **Start alarms with Claude Code's background-task feature,** not with `&`, `nohup` or `disown`. A detached alarm exits and wakes nobody.
- **Re-arm the alarm that fired, in the same turn, every time.** An alarm exits by design. If it is not restarted, the next event wakes nobody.

**Check:** stop a worker on purpose and confirm you are woken within minutes. The owner once had a heartbeat that ran all night in its own session and woke nobody, so test that an alarm actually reaches the orchestrator before you rely on it.

## Step 11. Use memory

Without memory, every new session asks the questions you already answered and repeats the mistakes it already made. Claude Code can keep memory notes across sessions, and the office folder holds the rest. Tell Claude to save every decision you make and every lesson learned, with the date:

- **Decisions** go in memory notes: one short note per decision, with the date and your words.
- **Mistakes** go in `~/office/LESSONS.md`: what happened, and the rule that now prevents it.

An example decision note:

```
Decision, 12 Mar: reviews may run by day and by night; only long red-team rounds are night-only.
Reason: the review queue backed up behind the night cut-off.
```

## Step 12. Stop anything prompting at night

One command waiting for approval froze the owner's orchestrator for six hours. Claude Code asks before running commands that are not on its allow list, and while a prompt waits, the session takes no turns, so alarms and heartbeats pile up unanswered. Before you leave it running:

- Add the routine commands your scripts use to the allow list in your Claude Code settings. [templates/claude-settings.json](../templates/claude-settings.json) is a minimal example: it allows the office scripts (including [scripts/lab-ctl.sh](../scripts/lab-ctl.sh), which pauses lanes, marks reviews superseded, stops its own jobs, removes clean worktrees, deletes merged branches, restores files and probes hosts), git and gh commands that do not push (status, log, diff, add, commit, fetch, merge, worktree add and prune, branch -d, restore, pr create, pr view; git in a worktree goes through `lab-ctl.sh git <worktree> ...`, because `git -C` matches no rule), [scripts/launch.sh](../scripts/launch.sh) for starting long jobs detached, edits to `specs/`, `STATE.md`, `NEXT-UP.md` and `LESSONS.md`, `ssh -o BatchMode=yes` probes, `mv`, and the one push wrapper ([scripts/push-branch.sh](../scripts/push-branch.sh)). It keeps `rm`, raw `git push`, uploads and settings edits gated. Gated commands are meant to wait for you, so never plan them for the night. Check the rule format against the official docs for your version.
- Let destructive cleanup run outside the session: [scripts/disk-guard.sh](../scripts/disk-guard.sh) from a launch agent, not `rm -rf` typed by Claude.
- Add a night rule to the standing brief: "Never run a command that might need my approval while I am away. Use `mv` to move things aside instead of deleting."

**Check:** before your first night, ask Claude to list every command it plans to run overnight and confirm none of them will prompt.

Next: [04 · Pipeline](04-pipeline.md)
