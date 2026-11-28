# 02 · Hardware

You can start with one Mac. This page shows the owner's full lab, what each machine does, and cheaper ways to get the same job done.

## The full kit

| Machine | Count | Specs | Job |
|---|---|---|---|
| **Mac mini** | 1 | Always on, on a UPS, remote KVM attached | Orchestrator host. Runs Claude Code, the scripts, the alert log and the alarms. Never sleeps |
| **Mac Studio** | 2 | Apple M5 Ultra, 512 GB unified memory, 4 TB SSD each | Full test-suite runs ("receipts") at the exact commit, and local models such as GLM via MLX |
| **NVIDIA DGX Spark** | 4 | GPU clock capped at about 1300 MHz, one job at a time each, automatic heat guard | DeepSeek (V4 Flash) as an always-on local reviewer and designer |
| **x86 Linux box** | 1 | A gaming laptop running Linux under WSL | Linux test runs on the same chip family as GitHub's CI runners |
| **MikroTik CRS812 switch** | 1 | 400G, 200G and 50G ports | Fast network for the Sparks |
| **NAS** | 1 | | Backups and archives of old work folders |
| **Owner's laptop** | 1 | Apple M5 Pro, 48 GB | The owner's own work. Not part of the lab loop |
| **Tailscale** | | | Private remote access to every machine |
| **GL.iNet Comet** | 1 | Remote KVM | See and type on the Mac mini from anywhere, even at the unlock screen after a restart |
| **UPS** | 1+ | | Keeps the orchestrator running through short power cuts |

```mermaid
flowchart LR
    phone["Your phone<br/>Claude app"] -->|Remote Control| mini
    kvm["Remote KVM"] --- mini
    ups["UPS"] --- mini
    mini["Mac mini<br/>orchestrator"] -->|ssh| studios["2 x Mac Studio<br/>receipts + GLM"]
    mini -->|ssh| linux["x86 Linux<br/>receipts"]
    mini -->|OpenAI-compatible API| sparks["4 x DGX Spark<br/>DeepSeek"]
    sparks --- switch["CRS812 switch"]
    mini -->|https| cloud["GitHub + cloud AIs"]
    mini -->|backups| nas["NAS"]
```

## What each machine does, and why

### The orchestrator host: Mac mini

The orchestrator must be awake when a job ends at 3 a.m. A laptop that sleeps when the lid closes, or goes travelling with you, is the wrong host. A Mac mini is small, quiet, cheap to run and easy to keep on.

What it needs:

- **Never sleep:** `sudo pmset -a sleep 0`.
- **Restart after a power cut:** `sudo pmset -a autorestart 1`.
- **A UPS** so short cuts do not restart it at all.
- **A remote KVM** (the owner uses a GL.iNet Comet). After a restart, a Mac with FileVault waits at the unlock screen before any software runs. A KVM lets you type the password from anywhere. Without one, a power cut while you travel stops the lab until you get home.
- **Login agents for anything that must survive a reboot.** In the owner's lab a heat guard was started by hand, did not come back after a crash, and stayed off for four days. Anything that guards the lab now starts as a macOS launch agent.

The orchestrator host should do orchestration only. Heavy builds and test runs go to other machines so the orchestrator stays responsive.

### Test machines: Mac Studios and a Linux box

A review reads code. A receipt runs it. The lab never merges without a full test-suite run at the exact commit, on both macOS and Linux, because some bugs only show on one system.

- **Mac Studios** are fast, have lots of memory and can run a full suite while also serving a local model. One heavy test run per Studio at a time: two suites at once on one machine gave false failures.
- **The x86 Linux box** matches the chip family GitHub's CI runners use, so a green Linux receipt predicts a green CI run. The owner uses a gaming laptop running Linux under WSL. Any x86 Linux machine works.

### Local AI: DGX Sparks and Mac Studios

Local models have no quota, so they carry the steady, high-volume work.

- **DGX Sparks run DeepSeek** as an always-on reviewer and designer. Each Spark runs one job at a time. The queue is a single lane per machine, so stale jobs are pruned when a newer round makes them pointless (see [05 · Operations](05-operations.md)).
- **Mac Studios run GLM via MLX.** 512 GB of unified memory holds large models that would need several GPUs elsewhere.

Expose every local model as an OpenAI-compatible endpoint (`http://GPU_HOST:PORT/v1`). Then every script and agent tool can talk to any of them the same way. Setup is in [03 · Setup](03-setup.md).

## Cheaper alternatives

| Full-lab item | Cheaper option | Trade-off |
|---|---|---|
| Mac mini as host | A Mac you already own, set to never sleep | It cannot travel with you or sleep |
| 2 x Mac Studio for receipts | Run tests on the orchestrator Mac and rely on GitHub CI | Slower feedback; CI minutes may cost money; the orchestrator gets busy |
| 2 x Mac Studio for local models | One Mac with plenty of unified memory running MLX | Smaller models, one job at a time |
| 4 x DGX Spark | One DGX Spark, or a Linux PC with an NVIDIA GPU running vLLM, llama.cpp or Ollama | Smaller models or slower answers; still unlimited |
| x86 Linux box | Any spare x86 PC with Linux, or GitHub CI as your Linux check | CI only runs after you push |
| 400G switch | Your normal home network | Fine for one or two GPU boxes; the fast switch matters when Sparks share large models |
| Remote KVM | None, if you are always near the machine | A power cut while away stops the lab |
| NAS | An external drive with scheduled backups | Manual swaps; less space |

The order to buy in, if you grow: a dedicated always-on host, then one GPU box for a local reviewer, then a Linux test machine, then more local capacity.

## Power, UPS and remote access

- **UPS on the orchestrator host and its network.** If the router loses power, the host is awake but cut off.
- **Auto-restart after power loss** on every machine that supports it.
- **Remote KVM** for the orchestrator host, so you can unlock it after a restart.
- **Tailscale** (or a similar private network) for access from outside your home. Do not open ssh ports to the internet.
- **Test a full restart before you travel.** Pull the power, wait, plug it back in, and check from your phone that the session, the alarms and the guards all come back.

## Heat management

GPU boxes running local models all night get hot. The owner's rules for the Sparks:

- **Cap the GPU clock.** The Sparks run at about 1300 MHz, below their maximum. A little speed traded for a lot less heat.
- **One job per machine at a time.** Jobs queue; they never stack.
- **An automatic heat guard.** A small script reads the board temperature and stops the model if it passes a set limit. It starts at boot as a system service, not by hand.
- **Idle heat and load heat are different problems.** A fix that cools an idle box may do nothing under a long job. After any change, run one long job while watching the temperature before queuing a night of them.
- **Read temperature over time, not once.** Board temperature can swing a lot within a couple of minutes of load. Judge by the guard's log, not a single reading.
- **Keep them cool:** space around each box, good airflow, and no stacking.

The orchestrator watches heat as part of its heartbeat. If the guard is not running, starting any GPU job is blocked until it is.

## Networking

- **Reserve a fixed address for every machine** in your router (a DHCP reservation). In the owner's lab, machines that got a new address from the router looked crashed for hours. If a machine seems down, first check whether it simply moved.
- **Probe machines with ssh, not ping.** Some systems block ping. Use `ssh -o BatchMode=yes -o ConnectTimeout=8 HOST true`. If that fails, check for a new address, then check whether the machine is asleep, before calling it crashed.
- **ssh keys from the orchestrator host to every lab machine.** No passwords in scripts.
- **A fast switch for GPU boxes** if they share large models over the network. The owner's Sparks sit on a MikroTik CRS812 with 400G, 200G and 50G ports.
- **One Thunderbolt cable between two Macs** on the default Thunderbolt Bridge. Several cables between the same two Macs on that default setup caused kernel panics in the owner's lab. Set up the network deliberately before adding more.
- **Placeholders in this repo:** `STUDIO_1_HOST`, `STUDIO_2_HOST`, `GPU_HOST`, `LINUX_HOST`. Replace them with your own ssh host names (set them in `~/.ssh/config`).

Next: [03 · Setup](03-setup.md)
