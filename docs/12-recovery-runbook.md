# 12 · Recovery runbook

Something will stop at the worst moment, usually while you are away, and a calm checklist beats guessing. Each entry gives the symptom you see, the check that tells you what really happened, and the fix. Most of these you can do from your phone, either by asking the orchestrator or through the remote KVM.

One rule runs through every entry: **look before you restart.** A machine that seems down has often just moved, fallen asleep or filled its disk, and restarting it hides the cause.

The questions to ask, in order, when the lab goes quiet:

```mermaid
flowchart TD
    q["The lab is quiet: no reports, idle workers"] --> p{"Is the session waiting<br/>on an approval prompt?"}
    p -- yes --> pa["Answer it, then allow-list<br/>or night-ban that command"]
    p -- no --> d{"Is the session alive?"}
    d -- no --> dk{"Is the Mac at the unlock<br/>screen on the KVM?"}
    dk -- yes --> u["Unlock, restart the session<br/>and its alarms"]
    dk -- no --> ns["Start a fresh session from<br/>STATE.md and the alert log"]
    d -- yes --> m{"Does ssh -o BatchMode=yes<br/>reach each machine?"}
    m -- no --> mv{"New address?"}
    mv -- yes --> r["Reserve the address,<br/>update ~/.ssh/config"]
    mv -- no --> sl{"Asleep?"}
    sl -- yes --> w["Wake it, fix its sleep setting"]
    sl -- no --> real["Only now: treat it as down"]
    m -- yes --> df{"Disk full?"}
    df -- yes --> c["Disk guard or move folders aside;<br/>rerun receipts from that time"]
    df -- no --> a["Alarms down? Re-arm them,<br/>then read the heartbeat"]
```

Linux hosts and WSL build boxes have their own recovery notes in [20 · Linux and WSL](20-linux-and-wsl.md).

---

## Orchestrator session frozen

**Symptom:** no reports for a long time; messages from your phone get no answer; workers sit idle.

**Check:**
1. Look at the session on the Mac (through the KVM if you are away). Is a command waiting for your approval? That is the most common cause (see "An approval prompt is waiting" below).
2. Is the session still running a very long command in the foreground?
3. Is the Mac itself responsive?

**Fix:**
- If a prompt waits: answer it (approve or deny). Then add a rule so it does not happen at night again.
- If a foreground command hangs: stop it, and ask the orchestrator to rerun that kind of work in the background with a time limit.
- If the session is unresponsive: see the next entry.

## Orchestrator session dead

**Symptom:** the session has ended or crashed; the phone shows nothing new.

**Check:** are the scripts, builders and receipts still running? Jobs started detached with `bash scripts/launch.sh ...` keep going without the session and keep writing to the alert log; `ls ~/office/running` shows them.

**Fix:**
1. Start a new [Claude Code](https://github.com/anthropics/claude-code) session in the office folder.
2. Tell it: "Read STANDING-BRIEF.md, STATE.md, NEXT-UP.md and LESSONS.md, run bash scripts/heartbeat-check.sh, read the alert log after the line in state/alerts.handled, and restart the alarms."
3. It re-arms alert-watch and the idle alarm with the background-task feature, and re-checks every job.
4. Turn Remote Control back on if needed.

Memory notes and the office folder are why a new session can pick up where the old one stopped.

## Mac restarted

**Symptom:** everything went quiet after a power cut or a crash.

**Check:** reach the Mac through the remote KVM. A Mac with FileVault waits at the unlock screen after a restart, and nothing runs until it is unlocked.

**Fix:**
1. Unlock it through the KVM.
2. Check that login agents came back: the heartbeat, the disk guard and any guard (for example a heat guard on GPU boxes).
3. Restart the Claude Code session and its alarms, as in "Orchestrator session dead".
4. Check that lab machines also came back. They may wait at their own unlock screens.
5. Ask the orchestrator for a heartbeat report and a list of jobs that were cut off, then re-queue them.

Prevention: a UPS, `sudo pmset -a autorestart 1`, guards as login agents, and a restart test before you travel.

## A machine is "missing"

**Symptom:** a lab machine does not answer; receipts or reviews for it are REFUSED.

**Check, in this order:**
1. **Did its address change?** Routers sometimes hand out new addresses. Look in the router's device list, or scan your network for the machine's ssh host key.
2. **Is it asleep?** Many machines sleep by default. Wake it (keyboard, wake-on-LAN, KVM) and check its sleep settings.
3. **Does ssh answer?** Use `ssh -o BatchMode=yes -o ConnectTimeout=8 HOST true`, not ping. Some machines block ping.
4. **Is its disk full?** A full disk can stop services from starting.
5. Only then: is it really down?

**Fix:** reserve a fixed address for it in the router, update `~/.ssh/config` if needed, fix its sleep settings, and re-queue its jobs.

## Disk full

**Symptom:** builds fail with odd errors; receipts finish suspiciously fast with few or no tests; `ACTION disk-low` lines.

**Check:** `df -h` on the affected machine. Then find the biggest folders: usually build output folders, old worktrees and logs.

**Fix:**
1. Let the disk guard clean idle build folders (`bash scripts/disk-guard.sh --clean`), or move old folders aside with `mv`.
2. Never remove a folder whose `.git` is a directory, or any folder a running job uses.
3. Re-run any receipt that ran while the disk was full. Its result is not trustworthy.
4. Lower the number of builds that run at once, and clean build folders as soon as their work is committed.

## A GPU box is hot

**Symptom:** the heat guard stopped a model; answers slow down; temperature warnings.

**Check:** read the heat guard's log over the last few minutes, not one reading. Is more than one job running? Is the clock cap still applied after a restart? Is the airflow blocked?

**Fix:**
1. Make sure only one job runs on that box.
2. Re-apply the GPU clock cap if a restart reset it (see [16 · Heat and power](16-heat-and-power.md)).
3. Clear space around the box and check fans and room temperature.
4. Before queuing a night of jobs, run one long job and watch the temperature.

## A worker CLI is out of quota

**Symptom:** a builder or reviewer fails at once with a usage or limit message; `ended:` lines show REFUSED or NO-REPORT within seconds.

**Check:** read the last lines of the job's log for a usage-limit message, and check the tool's usage page or command.

**Fix:**
1. Move that lane's work to a fallback tool from a different family than the builder, or to a local model.
2. Write down when the quota resets, as a memory note, so the orchestrator moves work back then.
3. Ask the owner before buying extra credits. That costs money.

## An approval prompt is waiting

**Symptom:** the session is quiet, alarms have fired but nothing happened, and the session shows a command asking for permission.

**Check:** read the command. Is it something routine (a script you use every day) or something risky (deleting, pushing, spending)?

**Fix:**
1. Approve or deny it.
2. If routine, add it to the allow list in your Claude Code settings so it never waits again.
3. If risky, keep it gated, and add a night rule to the standing brief: never run a command that might need approval while the owner is away. Use `mv` instead of `rm`, and leave cleanup to the disk guard.
4. Ask the orchestrator for a list of everything that queued up while it waited, and handle each alert.

## A WSL build box filled its disk

**Symptom:** Linux builds in WSL fail, WSL turns read-only mid-build, or the Windows drive is nearly full.

**Check:** free space on the Windows drive, and the size of WSL's virtual disk file. The virtual disk grows with every build and never shrinks on its own, even after you delete files inside it.

**Fix:**
1. Inside WSL, remove old build folders, then run `sudo fstrim -av` so the freed blocks are marked unused.
2. From Windows, run `wsl --shutdown`.
3. Compact the virtual disk with `diskpart`: `select vdisk file="PATH_TO_VHDX"`, `attach vdisk readonly`, `compact vdisk`, `detach vdisk`.
4. Restart WSL and check free space.

Prevention: clean old build folders after every merge, and a pre-flight that refuses a run below 30 GB free ([scripts/receipt-remote.sh](../scripts/receipt-remote.sh) does this with `MIN_FREE_GB`, 30 by default).

## A job "finished" but nothing happened next

**Symptom:** an `ended:` line appeared, but no review, receipt or merge followed.

**Check:** was the alert watcher running? Was the line's result one the next step expects (for example `DONE` and not `NO-REPORT`)? Did the builder leave uncommitted changes?

**Fix:** handle the line by hand (commit for the builder, start the reviews), re-arm the alarms, and add a heartbeat check for that gap.

Next: [13 · A day in the life](13-day-in-the-life.md)
