# 11 · Security for local AI

A local model server will do work for anyone who can reach it, and a lab network gives one machine ssh access to all the others. Left open, that is free compute for strangers and a path into every box you own. None of the fixes are exotic; all of them are easy to skip. Here is the whole list, then each part explained.

<p align="center"><img src="../images/trust-boundary.svg" alt="Trust boundaries: the public internet with no inbound ports, private access through Tailscale, the home network with reserved addresses, and protections on each model server and lab machine." width="760"></p>

| Do | Because |
|---|---|
| Bind model servers to the LAN or a [Tailscale](https://tailscale.com) address only | Nobody on the internet can reach them |
| Put an API key on every endpoint | A device on your network cannot use them by accident or on purpose |
| Firewall them | Only the orchestrator host can connect |
| Use ssh keys only, with no password logins | Passwords can be guessed; keys cannot |
| Keep secrets out of briefs | Anything a model reads can leak into logs and outputs |
| Update firmware on KVMs and switches | They sit on your network with deep access |
| Never enable vendor cloud features on a KVM | A KVM can type on your Mac; do not route it through someone else's servers |
| Reserve fixed addresses for lab machines | Firewall rules and ssh configs keep pointing at the right machine |

## Model servers

A model server that listens on every network interface, with no key, is reachable from anything that can reach the machine. Three layers close that: where it listens, who may ask, and what the firewall lets through.

**Bind to a private address, never the public internet.** Start each server on the machine's LAN address or its [Tailscale](https://tailscale.com) address (the `BIND_ADDRESS` placeholder in [03 · Setup](03-setup.md)), not on every interface, and never forward a model server's port on your router.

**Put an API key on every endpoint.** Most OpenAI-compatible servers accept a key that clients must send (check your engine's docs for the option). Keep the key in an environment variable or a file only the orchestrator's user can read, never in a brief, spec or committed file; [scripts/run-review.sh](../scripts/run-review.sh) reads it as `<NAME>_KEY`. If your engine has no key option, put a small reverse proxy in front of it that checks one.

**Firewall them.** On each model server, allow the model port only from the orchestrator host (and [Tailscale](https://tailscale.com), if you use it), using the system firewall on Linux or the built-in firewall or a packet filter rule on macOS. Then test from a different device that the port is refused.

Updates can undo all three, because an app or OS update can reset network settings or permissions. After every update, send a one-word prompt from the orchestrator and try the port from another device.

## ssh

ssh is how the orchestrator reaches every machine, so whoever holds its access holds the lab. Keys cannot be guessed and need no typing, which is why the lab uses them only:

- **Keys only.** Turn off password logins on every lab machine (`PasswordAuthentication no` in the ssh server config), after you have confirmed your key works.
- **One key per purpose.** The orchestrator host has its own key; do not copy your personal key onto lab machines.
- **Short names in `~/.ssh/config`,** so scripts never hold addresses or user names.
- **No ssh exposed to the internet.** Use [Tailscale](https://tailscale.com) or a similar private network for access from outside.

## Secrets and briefs

A secret in a prompt can end up in a provider's logs, a review output or a committed file, and you cannot take it back. The safe habit is to keep secrets away from every model:

- You log in to every tool yourself. The orchestrator never types or sees passwords, keys or tokens.
- No secrets in specs, briefs, logs, test fixtures or the office folder.
- Briefs for cloud reviewers carry no private paths, host names or customer data. [scripts/run-review.sh](../scripts/run-review.sh) refuses a brief that matches a private pattern; add your own internal names to its list.
- Local models can see more, because data stays on your machines. Still give them only what the job needs.
- Before committing any built file, check it does not embed home-folder paths or keys.

## KVMs, switches and other devices

Network devices are easy to forget and often have the deepest access of anything in the lab. A remote KVM in particular can see your screen and type on your Mac, including at the unlock screen. So treat them as seriously as the computers:

- **Update firmware** on the remote KVM, the switch, the router and the NAS, on a schedule (for example monthly).
- **Never enable vendor cloud features on a KVM.** Reach it only over your private network.
- **Change default passwords** on every device the day you plug it in, and store them in your password manager.
- **Keep management interfaces on the private network only.** Switch and NAS admin pages should not be reachable from outside.

## Addresses

A machine that gets a new address looks crashed, and may land outside your firewall rules. Reserving a fixed address for every lab machine in your router keeps firewall rules, ssh configs and scripts pointing at the right machine. If one does move, see [12 · Recovery runbook](12-recovery-runbook.md).

## Security work on your own product

Publishing a fix before users can install it tells attackers exactly where to look. So if your lab finds a security problem in software you have already released, keep the fix private until a fixed release is out. Never push such a branch to a public repository, and never describe the problem on a public status page. See [06 · Safety](06-safety.md).

> **Your choice:** how strict to be inside your own network depends on who else uses it. A home network with family devices deserves the full list; an isolated lab network can relax the firewall layer, but keys and private binding should stay.

Next: [12 · Recovery runbook](12-recovery-runbook.md)
