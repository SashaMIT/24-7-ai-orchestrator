# 14 · Power

A two-second power dip can undo a whole night: the orchestrator host reboots, waits at a lock screen, and every job that ended since goes unread until you get home. A UPS (uninterruptible power supply) and a few settings turn that into a non-event. This page covers what a UPS is for, how to size one, what goes on it, and how to test the whole chain.

## What a UPS is for

A UPS is a battery between the wall and your devices. When the mains power cuts or dips, it carries the load for a few minutes, long enough for most cuts to pass. That does three jobs in this lab:

- **It rides through cuts and dips,** so the orchestrator never notices short ones.
- **It protects the NAS from sudden power loss,** which can damage disks and corrupt a backup in the middle of writing it.
- **It avoids reboots while you are away,** which matters because a Mac with FileVault waits at the unlock screen after a restart, and nothing runs until someone unlocks it.

## How to size it

A UPS that is too small shuts off under load at the exact moment you need it. Its size is set by the watts of what you plug in, with headroom. Add up the power draw of every device that goes on it (from the label or the maker's specs), then choose a unit rated comfortably above that total.

The lab uses a 2000 VA / 1400 W line-interactive unit. Line-interactive units correct small voltage dips without switching to battery, which suits a home lab.

> **Your choice:** more headroom means longer runtime and less strain on the battery; less headroom is cheaper. If you only need to ride through short dips and let machines restart on their own after long cuts, you do not need a large battery.

## What goes on it, and what does not

The UPS should carry what keeps the lab reachable and its data safe, not everything. Big loads drain a battery in moments and leave nothing for the devices that matter.

<p align="center"><img src="../images/ups-wiring.svg" alt="Power wiring: the router, switches, a smart plug feeding the Mac mini, the NAS and the remote KVM on the UPS; the DGX Sparks and Mac Studios straight on the wall, restarting by themselves; the KVM connected to the Mac mini by HDMI and USB." width="720"></p>

| On the UPS | Not on the UPS |
|---|---|
| Router | Big GPU boxes (the DGX Sparks) |
| Switches | Mac Studios |
| Orchestrator host (the Mac mini, once it takes over) | |
| NAS | |
| Remote KVM | |

The Sparks and Mac Studios draw too much for a home UPS, and they restart by themselves after a cut. The orchestrator notices they came back on its next heartbeat and re-queues any job that was cut off.

## Pair it with

A UPS covers short cuts. Long cuts and the occasional hang need three more pieces, each closing a gap the UPS leaves:

- **`sudo pmset -a autorestart 1`** on every Mac, so a long cut that drains the battery ends with the machine booting by itself.
- **A smart plug on the Mac mini,** so you can power-cycle it remotely if it ever hangs. Combined with auto-restart, switching the plug off and on is a remote reboot.
- **A remote KVM** (the lab uses a [GL.iNet Comet](https://www.gl-inet.com/en-us/products/gl-rm1)), so you can type the unlock password after a restart from anywhere.

## Test it before you travel

A power setup you have never tested is a guess. So pull the plug once, on purpose, before you leave:

1. Pull the UPS's wall plug. Check that the router, switch, NAS and host stay up.
2. Plug it back in.
3. Restart the host itself (or use the smart plug), then unlock it through the KVM from your phone.
4. Check from your phone that the Claude session, its alarms and the guards all came back.
5. Check that the GPU boxes and Mac Studios came back and the heartbeat sees them.

Heat and power settings for the GPU boxes themselves are in [16 · Heat and power](16-heat-and-power.md).

Next: [15 · Virtual Office](15-virtual-office.md)
