# 18 · Network

The network decides how fast models talk across machines, how quickly code reaches build and test machines, and whether the orchestrator can tell a crashed machine from a moved one. Most lab networks start as a home router and grow a piece at a time, each piece solving a problem the last one caused. This page shows the owner's network, why each part exists, and your choices.

Simplified: exact cabling varies.

```mermaid
flowchart TB
    isp["Internet"] --- router["Home router + 1 Gb switch<br/>internet, Wi-Fi, addresses"]
    router --- host["Always-on Mac<br/>orchestrator, Tailscale gateway"]
    router --- studios["2 x Mac Studio<br/>1 Gb to the router,<br/>one Thunderbolt cable between them"]
    router --- linux["x86 Linux box"]
    router --- nas["NAS<br/>nightly backups"]
    router --- fast["MikroTik CRS812<br/>400G / 200G / 50G"]
    fast --- sparks["4 x DGX Spark<br/>one model split across all four over RDMA"]
    phone["Your phone or laptop away from home"] -.->|Tailscale| host
```

## The parts, and why each exists

**The home router** from the internet provider does internet, Wi-Fi and addresses. It is enough for most of a starter lab, and it is where you reserve fixed addresses.

**A high-speed switch for the GPU boxes.** When one model is split across several machines, every token needs data to cross between them, so the link between boxes sets the speed. The owner's four DGX Sparks sit on a MikroTik [CRS812](https://mikrotik.com/product/crs812_ddq) with ports at 400G, 200G and 50G, and split one model across all four over RDMA on that switch. RDMA lets one machine read another's memory directly, without the usual network overhead.

**A direct link between the two Mac Studios.** Splitting one model across two machines needs far more bandwidth than a 1 Gb router port gives, so the Studios are also cabled straight to each other with one Thunderbolt cable. Keep it to one cable on the default Thunderbolt Bridge unless you set the network up deliberately: several cables between the same two Macs caused kernel panics in the owner's lab (see [02 · Hardware](02-hardware.md#networking)).

**1 Gb is fine for commands, but slow for copying code to build and test machines and for backups.** A 10 Gb switch (for example the MikroTik [CRS312](https://mikrotik.com/product/crs312_4c_8xg_rm)) speeds up both.

**[Tailscale](https://tailscale.com)** gives private remote access without opening ports to the internet. The always-on Mac acts as the gateway into the home network, so from anywhere you can reach any lab machine through it.

**ssh keys between machines, no passwords,** so scripts never hold or wait for a password. See [11 · Security for local AI](11-security-local-ai.md).

**A fixed address per lab machine.** If the router hands a machine a new address, the orchestrator thinks it has crashed and stops sending it work. In the owner's lab that cost hours more than once. Reserve an address for each machine in the router (a DHCP reservation) and use short names in `~/.ssh/config`.

**A NAS** holds nightly backups of the office folder, memory notes and logs (see [06 · Safety](06-safety.md)).

**Model servers stay off the public internet.** They answer anyone who can reach them, so they listen only on the LAN or a [Tailscale](https://tailscale.com) address, behind a firewall and an API key.

## Your choices

Network upgrades are easy to overbuy. Spend where a real delay shows up:

> **Your choice: speed.** Start on plain 1 Gb. Add 10 Gb when copies hurt: when sending code to build and test machines or nightly backups take long enough to hold up the pipeline. A 400G-class switch only matters if you split one model across several GPU boxes.

> **Your choice: remote access.** [Tailscale](https://tailscale.com) through the always-on Mac is the owner's setup. Any private network that avoids opening ports works; what matters is that nothing in the lab is reachable from the public internet.

> **Your choice: Wi-Fi or cable.** Cable every lab machine you can. Wi-Fi drops and slows at the worst moments, and a machine that disappears for a minute can fail a test run.

## Checks after any change

A network change can quietly break what worked yesterday. After you add a switch, move a machine or update the router:

1. From the orchestrator host, run `ssh -o BatchMode=yes -o ConnectTimeout=8 HOST true` for every lab machine.
2. Send a one-word prompt to every model endpoint.
3. Check that reserved addresses still match (the router's device list).
4. From outside the house, reach the orchestrator host through [Tailscale](https://tailscale.com).

Next: [19 · GitHub CI](19-github-ci.md)
