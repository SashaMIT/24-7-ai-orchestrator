# Docs

The full guide, in the order you will need it: ideas first, then setup, then running, protecting and fixing the lab, then reference. Most of it is also in one document, [advanced-guide.pdf](../advanced-guide.pdf); chapter 22 is newer than the PDF.

| Chapter | What it covers |
|---|---|
| [01 Concepts](01-concepts.md) | Why hybrid, roles as cloud-or-local slots, why different AI families review each other, the words used everywhere |
| [02 Hardware](02-hardware.md) | What to buy at each budget, what each machine does, cheaper alternatives |
| [03 Setup](03-setup.md) | Twelve steps from one Mac to a working orchestrator, each with a check |
| [04 Pipeline](04-pipeline.md) | Build, review, test, merge: the gates, the merge rule, size rules, stacked changes |
| [05 Operations](05-operations.md) | Heartbeat, alarms, locks, disk guard, session lifecycle, quota pacing, reports |
| [06 Safety](06-safety.md) | What the orchestrator may do alone, what needs your yes, secrets, prompt injection |
| [07 Lessons](07-lessons.md) | What went wrong in a real lab and the rule each mistake left behind |
| [08 Beyond code](08-beyond-code.md) | Using the same discipline for research, content, operations and analysis |
| [09 Local AI engines](09-local-ai-engines.md) | Choosing an engine, running a local builder or reviewer, measuring it yourself, licences |
| [10 Costs](10-costs.md) | Every cost to plan for, starting cheap, when local pays off |
| [11 Security for local AI](11-security-local-ai.md) | Model servers, ssh, secrets, KVMs and switches, addresses |
| [12 Recovery runbook](12-recovery-runbook.md) | Symptom, check, fix, for everything that stops |
| [13 A day in the life](13-day-in-the-life.md) | One realistic day showing the rules and scripts working together |
| [14 Power](14-power.md) | UPS, automatic restart, remote unlock, power-cut recovery |
| [15 Virtual Office](15-virtual-office.md) | A live picture of every worker and machine, local first |
| [16 Heat and power](16-heat-and-power.md) | GPU clock caps, heat guards, cooling gates |
| [17 From mission to merge](17-mission-to-merge.md) | Milestones, checks, slices, specs and the booking grade |
| [18 Network](18-network.md) | Switches, fixed addresses, Tailscale, links between machines |
| [19 GitHub CI](19-github-ci.md) | One workflow, one required check, safe caches, the merge queue |
| [20 Linux and WSL](20-linux-and-wsl.md) | Keeping a Linux or WSL test machine alive and safe unattended |
| [21 Push judgment into determinism](21-determinism.md) | Guards before review, measuring your own rules, turning repeated findings into checks |
| [22 From busy to done](22-from-busy-to-done.md) | One owner per goal, proof on the installed product, tests that can say no, reviews that end |
