# 03 · Setup

From zero to a working orchestrator. Do the steps in order and check each one works before starting the next. Most steps can be a single plain-English request to Claude once step 2 is done: "Help me do step 6 of the setup guide."

A realistic first week:

| Day | Steps | You end the day with |
|---|---|---|
| 1 | 1 to 4 | An always-on Mac with Claude Code in an office folder, reachable from your phone |
| 2 | 5 | A standing brief Claude has read and summarised back to you |
| 3 | 6 | Your first builder running one small spec |
| 4 | 6 to 8 | A reviewer from another family, and a local model if you have one |
| 5 | 9 to 11 | Test receipts, heartbeat, alarms and memory |
| 6+ | | Let it run, and add one thing at a time |

---

## Step 1. Make the Mac always on

In Terminal:

```bash
sudo pmset -a sleep 0          # never sleep
sudo pmset -a autorestart 1    # power back on by itself after a power cut
pmset -g                       # check: sleep should be 0
```

Also:

- In System Settings, turn off any screen lock behaviour that logs you out, and allow the display to sleep (the display may sleep; the computer must not).
- Put the Mac and your router on a UPS.
- If you travel, attach a remote KVM so you can unlock the Mac after a restart.

**Check:** leave it overnight and confirm it is still awake in the morning.

## Step 2. Install Claude Code

Install the Claude desktop app, sign in, and open a Code session. Or install the command-line tool:

```bash
npm install -g @anthropic-ai/claude-code
```

See Anthropic's official Claude Code documentation for the current install options. 24/7 use needs a plan that allows heavy daily use. The owner runs Opus on high effort.

Start the session in a new folder, `~/office` (see step 4).

**Check:** ask Claude "What folder are you in, and what can you see?"

## Step 3. Turn on Remote Control

Remote Control streams the same Claude Code session to the Claude app on your phone, so you can read reports and answer questions from anywhere. Turn it on in Claude Code's settings, or ask Claude how to enable it in your version.

**Check:** send "How's it going?" from your phone and see the answer arrive.

## Step 4. Create the office folder

The office is the orchestrator's home. Everything it needs to remember or coordinate lives here.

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
└── state/              small state files, such as the last alert handled
```

```bash
mkdir -p ~/office/{scripts,specs,briefs,reviews,receipts,logs,running,alarms,locks,superseded,state}
touch ~/office/alerts.log ~/office/LESSONS.md
```

Keep the office out of any folder a cloud AI can read. Builders work in worktrees elsewhere, never in the office.

## Step 5. Write the standing brief

Copy [templates/STANDING-BRIEF.md](../templates/STANDING-BRIEF.md) to `~/office/STANDING-BRIEF.md` and fill it in:

- the goal and what "done" means;
- what Claude may do alone;
- what needs your yes, every time;
- how to report to you;
- night rules.

Then paste [templates/first-prompt.md](../templates/first-prompt.md) as your first message.

**Check:** ask Claude to summarise the brief in five lines. Fix anything it got wrong in the file, not in chat.

## Step 6. Add worker CLIs (you log in, not Claude)

Install each tool's command-line version and **log in yourself**. Claude never types passwords or handles keys.

| Tool | Role in the owner's lab | Install (check the vendor's docs; commands change) | Log in |
|---|---|---|---|
| Cursor agent CLI | Builder (Grok model) | `curl https://cursor.com/install -fsS \| bash` | `cursor-agent login` |
| OpenAI Codex CLI | Builder | `npm install -g @openai/codex` | `codex login` |
| Gemini CLI | Reviewer | `npm install -g @google/gemini-cli` | run `gemini` once and sign in |

Then ask Claude to adapt [scripts/run-build.sh](../scripts/run-build.sh) and [scripts/run-review.sh](../scripts/run-review.sh) for the tools you have: spec or brief in, job runs, one `ended:` line to the alert log when it finishes.

**Make "workers never push" a hard rule, not a hope.** Add a pre-push hook to your repository so only the orchestrator, on purpose, can push:

```bash
cat > YOUR_REPO/.git/hooks/pre-push <<'EOF'
#!/bin/sh
# Workers never push. The orchestrator sets ORCHESTRATOR_PUSH=1 for the one push it means to make.
[ "${ORCHESTRATOR_PUSH:-}" = "1" ] || { echo "pre-push: workers never push" >&2; exit 1; }
EOF
chmod +x YOUR_REPO/.git/hooks/pre-push
```

Worktrees share the main repository's hooks, so this covers every builder.

**Check:** run one tiny spec ("add a comment to the README") through one builder and see its `ended: BUILD` line in `alerts.log`.

## Step 7. Add local model servers

Run a model server that speaks the OpenAI-compatible API. Then any script or agent tool can use it by URL.

| Server | Good for | Example | Endpoint |
|---|---|---|---|
| vLLM | NVIDIA GPUs, high throughput | `vllm serve MODEL_NAME --host BIND_ADDRESS --port 8000` | `http://GPU_HOST:8000/v1` |
| llama.cpp | Any machine, GGUF models | `llama-server -m model.gguf --host BIND_ADDRESS --port 8080` | `http://GPU_HOST:8080/v1` |
| Ollama | Easiest start | `ollama pull MODEL_NAME` then `OLLAMA_HOST=BIND_ADDRESS ollama serve` | `http://GPU_HOST:11434/v1` |
| MLX | Apple Silicon (Mac Studio) | `mlx_lm.server --model MODEL_NAME --host BIND_ADDRESS --port 8080` | `http://STUDIO_1_HOST:8080/v1` |

Rules:

- **Listen on your private network only.** `BIND_ADDRESS` is the machine's address on your home network or Tailscale. Never expose a model server to the internet.
- **One job per GPU box.** Use [scripts/queue-lock.sh](../scripts/queue-lock.sh) so jobs wait their turn.
- **Check it answers:** `curl http://GPU_HOST:8000/v1/models`.
- **After any app or OS update, send a one-word prompt** to every endpoint. An update can change network permissions and quietly cut a tool off.

For plain reviews, [scripts/run-review.sh](../scripts/run-review.sh) sends the brief, with the diff attached, straight to `/v1/chat/completions`. For agent work (reading files, running commands), point an agent tool that accepts a custom OpenAI-compatible base URL at the same endpoint.

## Step 8. Set up ssh keys

The orchestrator host reaches every lab machine with an ssh key, never a password.

```bash
ssh-keygen -t ed25519 -C "orchestrator"     # once, on the orchestrator host
ssh-copy-id STUDIO_1_HOST                    # repeat for every lab machine
```

Give each machine a short name in `~/.ssh/config` so scripts use names, not addresses:

```
Host STUDIO_1_HOST
    HostName <the machine's reserved address>
    User <your user on that machine>
```

**Check:** `ssh -o BatchMode=yes STUDIO_1_HOST true` returns at once with no prompt.

## Step 9. Add test machines

Each test machine needs your project's toolchain and an ssh key from the orchestrator. Then [scripts/receipt-remote.sh](../scripts/receipt-remote.sh) copies the exact commit with `git archive` over ssh, runs the full suite, and saves a receipt: commit, host, passes, failures, time.

Things that bite:

- **macOS ssh sessions start with a low open-files limit.** Big builds fail with "Too many open files". The receipt script raises it with `ulimit -n` first.
- **`git archive` sends files, not history.** Tests that read git history fail on the copy. Run those few on a real checkout.
- **One full suite per machine at a time.** Two at once gave false failures in the owner's lab.

**Check:** run a receipt for your current main and compare the pass count with a local run.

## Step 10. Heartbeat and alarms

Two things wake the orchestrator: the clock, and the end of any job.

**The heartbeat** runs [scripts/heartbeat-check.sh](../scripts/heartbeat-check.sh) every 15 minutes. It prints one ACTION line per problem (idle worker, alarm down, stuck job, disk low) and nothing when all is well. Set it up two ways, so one covers the other:

1. **Inside the session:** a scheduled task in the Claude desktop app that targets this same session, or a recurring prompt such as `/loop 15m run scripts/heartbeat-check.sh and act on every ACTION line`.
2. **Outside the session:** a launch agent that runs the check every 15 minutes and appends any ACTION lines to `alerts.log`, which the alert watcher sees.

A launch agent, saved as `~/Library/LaunchAgents/lab.heartbeat.plist` and loaded with `launchctl load`:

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

**The alarms** are small scripts that wait, then exit when something happens. Claude Code tells the session when a background command exits, so an exit is a wake-up:

- [scripts/alert-watch.sh](../scripts/alert-watch.sh) exits when a new line lands in `alerts.log`.
- [scripts/idle-alarm.sh](../scripts/idle-alarm.sh) exits when a worker has been idle for more than a few minutes.

Two rules from hard experience:

- **Start alarms with Claude Code's background-task feature,** not with `&`, `nohup` or `disown`. A detached alarm exits and wakes nobody.
- **Re-arm the alarm that fired, in the same turn, every time.** An alarm exits by design. If it is not restarted, the next event wakes nobody.

**Check:** stop a worker on purpose and confirm you are woken within minutes. Test that an alarm actually reaches the orchestrator before you rely on it. The owner once had a heartbeat that ran all night in its own session and woke nobody.

## Step 11. Use memory

Tell Claude to save every decision you make and every lesson learned, with the date. Then it never asks the same question twice and does not repeat a mistake after a restart.

- **Decisions** go in memory notes: one short note per decision, with the date and your words.
- **Mistakes** go in `~/office/LESSONS.md`: what happened, and the rule that now prevents it.

An example decision note:

```
Decision, 12 Mar: reviews may run by day and by night; only long red-team rounds are night-only.
Why: the review queue backed up behind the night cut-off.
```

## Step 12. Stop anything prompting at night

Claude Code asks before running commands that are not on its allow list. While a prompt waits, the session takes no turns, so alarms and heartbeats pile up unanswered. Before you leave it running:

- Add the routine commands your scripts use to the allow list in your Claude Code settings (see the official docs for the rule format).
- Let destructive cleanup run outside the session: [scripts/disk-guard.sh](../scripts/disk-guard.sh) from a launch agent, not `rm -rf` typed by Claude.
- Add a night rule to the standing brief: "Never run a command that might need my approval while I am away. Use `mv` to move things aside instead of deleting."

**Check:** before your first night, ask Claude to list every command it plans to run overnight and confirm none of them will prompt.

Next: [04 · Pipeline](04-pipeline.md)
