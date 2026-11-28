# 02 · Hardware

Hardware decides what can run all night without a quota and what has to wait for a subscription. You can start with one Mac. This page shows the owner's full lab, what each machine does and why, and cheaper ways to get the same job done.

## The full kit

Each machine in the lab exists because something kept going wrong without it: missed alarms, false test results, idle hours, hot boards. The table lists the kit and the job each piece does.

| Machine | Count | Specs | Job |
|---|---|---|---|
| **Mac mini (orchestrator host)** | 1 | Never sleeps, restarts after a power cut | Runs [Claude Code](https://github.com/anthropics/claude-code), the scripts, the alert log and the alarms, 24/7 |
| **Mac Studio** | 2 | Apple M5 Ultra, 512 GB unified memory, 4 TB SSD each | 512 GB holds 300B+ mixture-of-experts weights alongside builds and tests: serve [GLM-5.3-Flash](https://huggingface.co/zai-org) with [TensorFold](https://github.com/ashhart/TensorFold) as a local model for building, reviewing or any other slot, run builds, and run every full test-suite run ("receipt") at the exact commit |
| **NVIDIA [DGX Spark](https://www.nvidia.com/en-us/products/workstations/dgx-spark/)** | 4 | GPU clock capped at about 1300 MHz, heat guard, cooling gate | [DeepSeek V4 Flash](https://huggingface.co/deepseek-ai) served by [TensorFold](https://github.com/ashhart/TensorFold), split across all four: a local model for building, reviewing, designs or any other slot |
| **x86 Linux box** | 1 | A gaming laptop running Linux under WSL | Linux test runs on the same chip family as GitHub's CI runners |
| **MikroTik [CRS812](https://mikrotik.com/product/crs812_ddq) switch** | 1 | 400G, 200G and 50G ports | Fast network for the Sparks, carrying the RDMA ring between them |
| **NAS** | 1 | | Backups and archives of old work folders |
| **[Tailscale](https://tailscale.com)** | | | Private remote access to every machine |
| **[GL.iNet Comet](https://www.gl-inet.com/en-us/products/gl-rm1)** | 1 | Remote KVM | See and type on the Mac mini from anywhere, even at the unlock screen after a restart |
| **UPS** | 1 | 2000 VA / 1400 W, line-interactive | Router, switches, Mac mini, NAS and KVM ride through cuts and dips. See [14 · Power](14-power.md) |

The diagram shows how they connect once the Mac mini takes over: everything is reached from the orchestrator host, and you reach the host from your phone.

```mermaid
flowchart LR
    phone["Your phone<br/>Claude app"] -->|Remote Control| mini
    kvm["Remote KVM"] --- mini
    ups["UPS: router, switches,<br/>Mac mini, NAS, KVM"] --- mini
    mini["Orchestrator host<br/>(Mac mini)"] -->|ssh| studios["2 x Mac Studio<br/>GLM-5.3-Flash on TensorFold,<br/>builds + full test receipts"]
    mini -->|ssh| linux["x86 Linux<br/>receipts"]
    mini -->|OpenAI-compatible API| sparks["4 x DGX Spark<br/>DeepSeek V4 Flash on TensorFold<br/>building or reviewing, plus designs"]
    sparks --- switch["CRS812 switch<br/>RDMA ring"]
    mini -->|https| cloud["GitHub + cloud AIs"]
    mini -->|backups| nas["NAS"]
```

## What each machine does, and why

### The orchestrator host

The orchestrator must be awake when a job ends at 3 a.m., or that job's result sits unread until morning and every machine waiting on it idles. A laptop is the wrong long-term host: it sleeps when the lid closes, it travels with you, it competes with your own work for memory, and a restart while you are away can leave it at a lock screen nobody can reach. The owner's lab runs it on a Mac mini. A Mac mini is small, quiet, cheap to run and easy to keep on.

Each setting below closes one of those gaps:

- **Never sleep** (`sudo pmset -a sleep 0`), because a sleeping host misses every job that ends.
- **Restart after a power cut** (`sudo pmset -a autorestart 1`), because otherwise a long cut leaves it off until someone presses the button.
- **A UPS,** so short cuts and dips do not restart it at all. Details in [14 · Power](14-power.md).
- **A remote KVM** (the lab uses a GL.iNet Comet). After a restart, a Mac with FileVault waits at the unlock screen before any software runs, and a KVM lets you type the password from anywhere. Without one, a power cut while you travel stops the lab until you get home.
- **Login agents for anything that must survive a reboot.** In the owner's lab a heat guard was started by hand, did not come back after a crash, and stayed off for four days. Anything that guards the lab now starts as a launch agent or system service.

Heavy builds and test runs slow the orchestrator down, so ideally the host does orchestration only and heavy work goes to other machines. In practice the owner's laptop has also run builders, which is why the lessons cap parallel builds on the orchestrator host; a dedicated host with only orchestration on it avoids that trade.

> **Your choice:** a dedicated host is not required to start. A Mac you already own works if you keep it awake and at home. Move to a dedicated host when you start travelling or when other work on the same machine slows the orchestrator down.

### Build, test and local-model machines: Mac Studios and a Linux box

Reviews read code; they do not run it. In the owner's lab two reviewers passed a change whose full test run then found two failing tests. So no change merges without a full test-suite run at the exact commit, on both macOS and Linux, because some bugs only show on one system.

- **The Mac Studios** are the most powerful machines in the lab. With 512 GB of unified memory each, they serve a large local model, run builds and run full test suites, and can do these at the same time with care: a test run uses a fresh checkout at the exact commit in its own build folder, and builds are capped while a test run is going. Two full suites at once on one machine gave false failures, so each Studio runs one full suite at a time.
- **The x86 Linux box** matches the chip family GitHub's CI runners use, so a green Linux receipt predicts a green CI run. The owner uses a gaming laptop running Linux under WSL. Any x86 Linux machine works. Keeping a Linux or WSL machine alive unattended (power-on after a cut, services that start without a login, the WSL virtual disk) is covered in [20 · Linux and WSL](20-linux-and-wsl.md). If you use WSL, know that its virtual disk grows with every build and never shrinks on its own: it filled the owner's Windows drive three times in four days and once made WSL go read-only mid-build. Clean old build folders after every merge, refuse runs below 30 GB free, and see [12 · Recovery runbook](12-recovery-runbook.md#a-wsl-build-box-filled-its-disk) for how to shrink it.

> **Your choice:** if your product runs on one platform only, one test machine may be enough. If it ships on several, test on each, because a change that compiles everywhere can still fail tests on one.

### Local AI: DGX Sparks and Mac Studios

Local models have no per-token bill and nobody can rate-limit them, so they can fill any slot that runs on every change: building, reviewing or designs. Which slot each one fills is your choice, and it can change.

- **The Sparks serve DeepSeek V4 Flash with [TensorFold](https://github.com/ashhart/TensorFold)** (a no-spin build), with the model split across all four over an RDMA ring on the fast switch. DeepSeek can build or review, and writes designs. Its queue is a single lane, so stale jobs are pruned when a newer round makes them pointless (see [05 · Operations](05-operations.md)). The Sparks ran [vLLM](https://github.com/vllm-project/vllm) before the lab moved to [TensorFold](https://github.com/ashhart/TensorFold).
- **The Mac Studios serve GLM-5.3-Flash with [TensorFold](https://github.com/ashhart/TensorFold),** for building or reviewing, alongside their builds and test runs. GLM-5.3-Flash is a 320B mixture-of-experts model with 18B active parameters, and 512 GB of unified memory per Studio holds models that would need several GPUs elsewhere. The owner's published speed results: [GLM-5.3-Flash at 141 tok/s on two Mac Studio M5 Ultras](https://github.com/SashaMIT/GLM-5.3-Flash-320B-MoE-141-tok-s-on-2x-Mac-Studio-M5-Ultra-512GB).

Scripts and agent tools are simpler when every model looks the same, so expose each local model as an OpenAI-compatible endpoint (`http://GPU_HOST:PORT/v1`). Then you can change engines without changing scripts. Setup is in [03 · Setup](03-setup.md); choosing an engine is in [09 · Local AI engines](09-local-ai-engines.md).

> **Your choice:** how much to run locally. Start with one slot, such as a reviewer, a builder for small slices, or test runs. Check the local model against a frontier reviewer on changes with known bugs, and move more work local only once it holds up.

## Cheaper alternatives

Most of the full kit can be replaced by something you already own, at the cost of speed, capacity or convenience. The table shows the trade for each item.

| Full-lab item | Cheaper option | Trade-off |
|---|---|---|
| Mac mini as host | A Mac you already own, set to never sleep | It cannot travel with you or sleep |
| 2 x Mac Studio for builds and receipts | Run builds and tests on the orchestrator Mac and rely on GitHub CI | Slower feedback; CI minutes may cost money; the orchestrator gets busy |
| Mac Studios for local models | One Mac with plenty of unified memory running [TensorFold](https://github.com/ashhart/TensorFold), [MLX](https://github.com/ml-explore/mlx) or [llama.cpp](https://github.com/ggml-org/llama.cpp) | Smaller models, one job at a time |
| 4 x DGX Spark | One DGX Spark, or a Linux PC with an NVIDIA GPU running [TensorFold](https://github.com/ashhart/TensorFold), [vLLM](https://github.com/vllm-project/vllm), [llama.cpp](https://github.com/ggml-org/llama.cpp) or [Ollama](https://github.com/ollama/ollama) | Smaller models or slower answers; still no per-token bill |
| x86 Linux box | Any spare x86 PC with Linux, or GitHub CI as your Linux check | CI only runs after you push |
| 400G switch | Your normal home network | Fine for one or two GPU boxes; a fast switch matters when one model is split across several boxes |
| Remote KVM | None, if you are always near the machine | A power cut while away stops the lab |
| NAS | An external drive with scheduled backups | Manual swaps; less space |

Each step in a growing lab removes the bottleneck the previous setup hits first. That gives a natural order to buy in: a dedicated always-on host, then one GPU box for a local builder or reviewer, then a Linux test machine, then more local capacity. Costs are discussed, without prices, in [10 · Costs](10-costs.md).

## Power, UPS and remote access

A lab that stops at the first power flicker cannot be left alone. The fix is a small chain: a UPS rides through short cuts, auto-restart brings machines back after long ones, and a remote KVM lets you unlock the host from anywhere. In short (full guide in [14 · Power](14-power.md)):

- **The UPS carries the router, switches, Mac mini, NAS and KVM,** not the big GPU boxes or Mac Studios, which draw too much and restart by themselves after a cut.
- **Auto-restart after power loss** on every machine that supports it.
- **A smart plug on the Mac mini,** so you can power-cycle it remotely if it ever hangs.
- **A remote KVM** for the orchestrator host, so you can unlock it after a restart.
- **[Tailscale](https://tailscale.com)** (or a similar private network) for access from outside your home, instead of opening ssh ports to the internet.
- **A full restart test before you travel:** pull the plug, wait, plug it back in, and check from your phone that the session, the alarms and the guards all come back.

## Heat management

A GPU box that overheats stops its model, and a stopped model is slower than a slow one. Boxes running local models all night get hot, so the owner trades a little speed for steady, cool running. On the Sparks that means:

- **a GPU clock cap** of about 1300 MHz, made permanent at boot (the DGX Spark has no settable power limit, so the clock is the lever);
- **a heat guard** that stops the model at 90 C, and **a cooling gate**: a new job starts only when every board is below 80 C;
- **one job per Spark at a time,** and **a launch guard** that refuses Spark jobs if any Spark is missing its cap;
- **a no-spin engine build,** so idle boards are not kept warm by busy-waiting threads;
- **physical airflow:** boxes upright with space between them.

Every one of those is a choice between cool and steady and fast. [16 · Heat and power](16-heat-and-power.md) explains each setting, how the owner arrived at 1300 MHz, and how to pick your own number.

## Networking

Most "crashed" machines in the owner's lab were not crashed at all: they had a new address, were asleep, or blocked ping. Stable names and the right probe prevent hours of false alarms.

- **Reserve a fixed address for every machine** in your router (a DHCP reservation). Machines that got a new address from the router looked crashed for hours. If a machine seems down, first check whether it simply moved.
- **Probe machines with ssh, not ping,** because some systems block ping. Use `ssh -o BatchMode=yes -o ConnectTimeout=8 HOST true`. If that fails, check for a new address, then whether the machine is asleep, before calling it crashed.
- **Use ssh keys from the orchestrator host to every lab machine,** so scripts never hold passwords.
- **Give GPU boxes a fast switch** if they split one model between them. The owner's Sparks sit on a MikroTik CRS812 with 400G, 200G and 50G ports, carrying the RDMA ring that links them.
- **Use one Thunderbolt cable between two Macs** on the default Thunderbolt Bridge. Several cables between the same two Macs on that default setup caused kernel panics in the owner's lab. Set up the network deliberately before adding more.
- **Lock it down** with API keys on model endpoints, firewalls and keys-only ssh. See [11 · Security for local AI](11-security-local-ai.md).
- **Faster copies.** On 1 Gb, copying code to build and test machines and running backups is the slow part; a 10 Gb switch speeds both. The whole network, and when each upgrade is worth it, is in [18 · Network](18-network.md).
- **Replace the placeholders** in this repo (`STUDIO_1_HOST`, `STUDIO_2_HOST`, `GPU_HOST`, `LINUX_HOST`) with your own ssh host names, set in `~/.ssh/config`.

Next: [03 · Setup](03-setup.md)
