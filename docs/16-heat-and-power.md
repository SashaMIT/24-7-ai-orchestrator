# 16 · Heat and power

A GPU box that overheats stops its model, and a stopped model is slower than a slow one: the job fails, waits for the box to cool, and starts again. Boxes running local models all night, in a home rather than a data centre, get hot. Every setting on this page is a choice between running cool and steady and running fast. This page explains each one, how the owner arrived at their settings on the DGX Sparks, and how to pick your own.

## The lever: a GPU clock cap

Heat comes from power, and on most GPUs you would simply set a lower power limit. The [DGX Spark](https://www.nvidia.com/en-us/products/workstations/dgx-spark/) (GB10) has no settable power limit: `nvidia-smi -pl` gives N/A. The lever that remains is the GPU clock. A lower maximum clock means less power and less heat, at the cost of fewer tokens per second.

The cap is set with `nvidia-smi -lgc 0,<MHz>` and made permanent at boot by [sparkLimiter](https://github.com/MiaAI-Lab/sparkLimiter), so a restart cannot quietly remove it.

## How the owner chose 1300 MHz

The right number is found by watching what happens, not by guessing. The owner's history on the Sparks:

| Cap | From | What happened |
|---|---|---|
| 1800 MHz | 10 Nov | Boards still reached 86 to 93 C under long jobs. The heat guard stopped the model about 13 times between 3 and 21 Nov |
| 1500 MHz | 21 Nov, morning | Three heat stops that afternoon at 95 C, even with extra airflow |
| 1300 MHz | 21 Nov, since then | Stable |

The cost is lower tokens per second. The owner chose steady over fast, because a stopped model is slower than a slow one.

<p align="center"><img src="../images/heat-thresholds.svg" alt="Illustrative chart, not measured data: board temperature over a long job at 1800, 1500 and 1300 MHz caps, against the 78 C build start, 80 C cooling gate, 85 C build pause and 90 C heat-guard stop." width="760"></p>

## Your choice: how hard to run

There is no single correct setting. It depends on your room, your airflow, how long your jobs run and whether you are there to notice a stop.

| | Max speed | Balanced | Cool and steady |
|---|---|---|---|
| **Clock** | No cap, or a high one | A moderate cap | A low cap (the owner's 1300 MHz) |
| **Speed** | Fastest per token | Slightly slower | Slower per token |
| **Noise** | Loudest | Moderate | Quietest |
| **Heat stops** | Likely on long jobs in a warm room | Occasional | Rare |
| **Hardware life** | Most heat stress | Less | Least heat stress |
| **Suits** | Short jobs while you watch | A cool room, mixed jobs | Long jobs overnight, unattended |

## Apply and undo a cap

A cap is easy to set and easy to lose, so apply it, check it, then make it permanent.

1. **Check the current clocks:** `nvidia-smi --query-gpu=clocks.gr,clocks.max.gr,temperature.gpu --format=csv`
2. **Apply a cap:** `sudo nvidia-smi -lgc 0,1300` (replace 1300 with your number).
3. **Check it took effect:** run step 1 again under load and see the clock stay at or below the cap.
4. **Make it permanent at boot,** with [sparkLimiter](https://github.com/MiaAI-Lab/sparkLimiter) or a boot-time service of your own, so a restart cannot remove it.
5. **Undo it:** `sudo nvidia-smi -rgc` resets the locked clocks to the default (and remove or change the boot-time setting, or it comes back at the next restart).

## Pick your own number

You only learn your box's limit under your conditions, so test with real, long jobs:

1. Start at a cap you think is safe, or at no cap if you are watching.
2. Run your longest real job while watching the board temperature over time.
3. If there are no heat stops across several long jobs, raise the cap a step and repeat.
4. When you see stops, or temperatures that approach your guard's limit, step back down one level, and stay there.
5. Re-test after any change: a new engine build, a new model, a warmer season, moving the boxes.

## The guards around the cap

<p align="center"><img src="../images/heat-guards.svg" alt="Five layered thermal guards protecting a Spark job: launch guard, queue lock, and cooling gate before launch, a live heat guard pausing builds at 85 C and stopping the model at 90 C, and a no-spin idle engine afterward." width="760"></p>

A cap reduces heat; it does not guarantee safety, and it can be lost after a reset. So the owner runs layers of guards, each catching what the others miss:

- **A heat guard:** a background watcher reads board temperatures and stops the model at 90 C, before the hardware has to protect itself.
- **A cooling gate:** a new job starts only when every board is below 80 C, so jobs never start on a box that is already hot. Builds on a Spark start only at or below 78 C with the GPU idle, and pause at 85 C or when the GPU gets busy.
- **One job per Spark at a time,** so loads never stack.
- **A launch guard** that refuses to start Spark jobs if any Spark is missing its clock cap, so a reset machine cannot run hot by accident.
- **A no-spin engine build,** so idle boards are not kept warm by threads busy-waiting for work (see [09 · Local AI engines](09-local-ai-engines.md)).

Every new or reset Spark gets the same defaults: the clock cap, the no-spin engine build and the heat guard.

> **Your choice:** the guard and gate temperatures above are the owner's. A lower gate means more waiting between jobs and cooler running; a higher one means less waiting and more heat stops. Keep the guard below the temperature where the hardware throttles or shuts itself down.

## Checks the scripts can run

A guard nobody checks can be off for days. Two settings in `~/office/lab.env` turn the guards above into checks the lab scripts actually run (adapt the host name, service name and sensor path to your machines):

```bash
# Every heartbeat: each command must pass, or the heartbeat prints "ACTION guard-down".
GUARD_CHECK_CMDS="ssh -o BatchMode=yes GPU_HOST systemctl is-active --quiet heat-guard"

# Before any local model job (run-build.sh and run-review.sh): the cooling gate.
# Passes only when the hottest thermal zone on the box is below 80 C.
PRE_LOCAL_CMD="ssh -o BatchMode=yes GPU_HOST 'cat /sys/class/thermal/thermal_zone*/temp' | awk '{ if (\$1 > m) m = \$1 } END { exit !(m < 80000) }'"
```

A clock-cap check belongs in `GUARD_CHECK_CMDS` too: a command on the box that exits non-zero when the cap is missing (read the locked clock from your driver's `nvidia-smi -q -d CLOCK` output, or from the status your cap service writes). Test each command by hand once, with the guard stopped, to see it fail.

## Physical cooling

Settings can only do so much if hot air has nowhere to go. The owner stands the boxes upright with space between them, and stands them over an air purifier. An air purifier helps with dust, but it is not cooling: what keeps boards cool is plain airflow, meaning fans that move room air past the boxes and a clear path for warm exhaust to leave. Watch for a box stuck in a low-power state: in the owner's lab, a full power cycle cleared one.

## What to monitor

A single temperature reading misleads, because board temperature can swing a lot within a couple of minutes of load. Watch trends instead:

- **Board temperature over time,** from the heat guard's log (on Linux the sensors are under `/sys/class/thermal`).
- **Heat stops per day:** the most honest measure of whether your cap is right.
- **The GPU clock under load,** to confirm the cap is still applied.
- **Whether the heat guard is running.** The heartbeat should flag it as an ACTION if not, and block GPU jobs until it is back.
- **Idle temperature,** to spot busy-waiting software or a box stuck in an odd power state.

A dashboard such as [sparkDash](https://github.com/MiaAI-Lab/sparkDash) shows temperature, clock and memory for each Spark; see [15 · Virtual Office](15-virtual-office.md). Power for the rest of the lab is in [14 · Power](14-power.md).

Next: [17 · From mission to merge](17-mission-to-merge.md)
