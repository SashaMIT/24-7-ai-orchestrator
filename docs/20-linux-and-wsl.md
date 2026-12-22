# 20 · Linux and WSL

Most of the setup guide uses macOS tools (`pmset`, launch agents, FileVault), because the owner's orchestrator and Studios are Macs. A Linux machine left alone has the same three enemies (a restart nobody notices, a service that does not come back, a disk that fills) and different tools for each. A Linux build box running under Windows WSL adds a few more. This page gives the Linux and WSL equivalents.

## Services that survive a restart: systemd

On a Mac, a launch agent restarts a script after a reboot. On Linux the equivalent is a systemd unit. A user unit normally runs only while you are logged in, which is useless on an unattended box, so first let your user's services run without a login:

```bash
sudo loginctl enable-linger "$USER"
```

Then a timer runs the heartbeat (or the disk guard) every 15 minutes. Save these as `~/.config/systemd/user/lab-heartbeat.service` and `~/.config/systemd/user/lab-heartbeat.timer`:

```ini
# lab-heartbeat.service
[Unit]
Description=Lab heartbeat check

[Service]
Type=oneshot
ExecStart=/bin/bash -c '"$HOME/office/scripts/heartbeat-check.sh" --to-alerts'
```

```ini
# lab-heartbeat.timer
[Unit]
Description=Run the lab heartbeat every 15 minutes

[Timer]
OnBootSec=2min
OnUnitActiveSec=15min

[Install]
WantedBy=timers.target
```

```bash
systemctl --user daemon-reload
systemctl --user enable --now lab-heartbeat.timer
systemctl --user list-timers          # check it is scheduled
```

The disk guard is the same pair of files with `disk-guard.sh` in place of the heartbeat. systemd user units also start with a minimal `PATH`, so set it in the service:

```ini
# lab-disk-guard.service (with a lab-disk-guard.timer like the one above)
[Service]
Type=oneshot
Environment=PATH=/usr/local/bin:/usr/bin:/bin
ExecStart=/bin/bash -c '"$HOME/office/scripts/disk-guard.sh" --clean'
```

A local model server is the same idea as a long-running service: a `.service` file with `Restart=always`, enabled with `systemctl --user enable --now`, so the engine comes back after a crash or a reboot. Keep its API key in a file only that user can read (see [06 · Safety](06-safety.md#secrets-for-jobs-that-run-without-you)), never in the unit file itself if the unit lives in a shared or backed-up folder.

## Power on after a power cut

`pmset -a autorestart 1` has no Linux command equivalent: the setting lives in the firmware. In the BIOS or UEFI setup, look for an option such as "Restore on AC power loss" or "AC power recovery" and set it to "Power on" (or "Last state"). Test it the same way as on a Mac: pull the plug, plug it back in, and check the machine and its services come back.

Laptops usually lack this option, but they ride through short cuts on their battery. What stops them instead is sleep: set the power plan to never sleep while plugged in, and make closing the lid do nothing.

## A firewall: ufw

A model server or ssh daemon answers anyone who can reach it. On Ubuntu and similar systems, `ufw` keeps the rules short:

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow in on tailscale0                                     # private remote access
sudo ufw allow from ORCHESTRATOR_ADDRESS to any port 22 proto tcp   # ssh from the orchestrator only
sudo ufw allow from ORCHESTRATOR_ADDRESS to any port 8000 proto tcp # the model server
sudo ufw enable
sudo ufw status verbose
```

Then try the ports from another device on your network and check they are refused. More on locking down local AI is in [11 · Security for local AI](11-security-local-ai.md).

## Disk encryption on a headless machine: the trade-off

Full-disk encryption protects the data if the machine is stolen, but it asks for a passphrase at boot, before ssh or any service runs. On a box nobody sits in front of, that turns every power cut into a stopped machine. There is no free answer, only choices:

| Option | What you get | What you give up |
|---|---|---|
| Remote KVM, type the passphrase | Full protection | Someone must act after every restart |
| An ssh server in the early boot environment (for example dropbear in the initramfs) | Unlock from anywhere over ssh | More setup; one more service to keep secure |
| Automatic unlock with the machine's TPM | Unattended restarts | A thief who takes the whole machine may get the data |
| Encrypt only the data folders, not the system disk | The machine boots and its services start | Secrets on the system disk are not protected |

> **Your choice:** for a lab machine holding only build caches and public models, automatic unlock or data-only encryption is often enough. For a machine holding customer data or keys, keep the passphrase and plan for the KVM.

## Keeping a WSL build box alive

The owner's Linux test box is a gaming laptop running Linux under WSL. WSL is convenient but was built for interactive use, so it has habits that stop an unattended box:

- **It shuts down when idle.** WSL stops its virtual machine a short while after the last session ends. Tell it not to, in `%UserProfile%\.wslconfig` on the Windows side:

  ```ini
  [wsl2]
  vmIdleTimeout=-1
  ```

  Then run `wsl --shutdown` once so the setting applies.
- **Windows Update restarts the machine.** Set active hours to cover the hours the box runs jobs, and check for pending restarts before a long night. A restart also needs ssh and your services to come back on their own.
- **ssh must start without a login.** Enable systemd inside WSL (`[boot]` then `systemd=true` in `/etc/wsl.conf`), enable the ssh service there, and add a Windows scheduled task that starts your WSL distribution at boot so it is running when the orchestrator calls.
- **The virtual disk only grows.** Every build makes it bigger and it never shrinks by itself; in the owner's lab it filled the Windows drive three times in four days and once made WSL read-only mid-build. Clean old build folders after every merge, refuse runs below 30 GB free, and see [12 · Recovery runbook](12-recovery-runbook.md#a-wsl-build-box-filled-its-disk) to shrink it. Better: let [scripts/space-keeper.sh](../scripts/space-keeper.sh) run that shrink by itself whenever the Windows drive drops under 60 GB free.
- **Probe it with ssh, not ping.** Windows often blocks ping, so a healthy box can look down.

## A Linux orchestrator host

Nothing in the pattern needs a Mac. On a Linux host, use systemd user timers instead of launch agents for the heartbeat and the disk guard, `lockf` becomes `flock` (the queue script picks whichever exists), and the steps above replace `pmset`. Claude Code's install and Remote Control are described in Anthropic's official documentation for each platform.

Next: [21 · Push judgment into determinism](21-determinism.md)
