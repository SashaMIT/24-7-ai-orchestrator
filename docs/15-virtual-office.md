# 15 · Virtual Office

Reading logs on a phone is slow, and an idle machine or a hot board hides easily in a wall of text. A live picture shows at a glance what is busy, idle, hot or stuck. The owner's lab has one: a page that draws every worker and machine as an animated office, updated every 15 minutes, viewable from a phone. This page explains how it works and how to build your own.

<p align="center"><img src="../images/photos/virtual-office.jpg" alt="The Virtual Office: every worker and machine with its live state." width="760"></p>
<p align="center"><em>The owner's Virtual Office: each worker and machine with its live state.</em></p>

## Local-first by default

Status data says a lot about your lab: which machines exist, what they are working on, what is stuck. The simplest dashboard keeps all of it on your own machines and needs nothing but a file and a browser:

1. **A read-only snapshot script** (Python, for example) runs every 15 minutes from a launch agent, a systemd timer or cron. It reads the alert log, the job queues and machine status, and writes one JSON document.
2. **It writes atomically:** to a temporary file in the same folder, then `mv` over `~/office/state/dashboard.json`, so the page never reads a half-written file.
3. **One static `index.html`** reads that JSON every minute and draws the office.
4. **Serve the folder on `127.0.0.1`** (for this machine) or on the machine's [Tailscale](https://tailscale.com) address (for your phone), never on a public address. Any static file server works, for example `python3 -m http.server 8080 --bind 127.0.0.1`.

## Optional: a hosted view you can share

When you want to share the view with someone outside your network, the owner's lab also publishes the same data as a Claude artifact. The design keeps it harmless: one script only reads, one page only shows, and a small database sits between them.

```mermaid
flowchart LR
    src["Alert log, job queues,<br/>machines, sparkDash"] -->|read only| snap["Snapshot script<br/>every 15 min"]
    snap -->|"one JSON document<br/>(version check)"| db[("Page database<br/>collection 'office', doc 'state'")]
    db --> page["Virtual Office page<br/>rooms, workers, progress, events"]
    page --> you["You and anyone<br/>you share it with"]
```

The page is a Claude artifact: a private web page hosted on claude.ai, with a small built-in database.

**The data.** A read-only snapshot script (Python) runs every 15 minutes from a scheduled task. It collects status from the alert log, the job queues and the machines, and writes one JSON document with these sections:

| Section | What it holds |
|---|---|
| `progress` | Goal counters: done and total |
| `factory` | Each production line: name, who, count, unit, state, note |
| `entities` | Each worker or machine: name, room, state, doing, facts (about 30 in the owner's lab) |
| `events` | The last 40 log lines |
| `board` | To do, doing, done |
| `library` | Links to key documents |
| `people` | The owner's row |

**Sending it.** Two writers updating the same document at once can wipe out each other's changes. So the scheduled task writes the JSON into the page's database (collection `office`, document `state`) with a version check: a write only lands if the document has not changed since it was read.

**Showing it.** The page reads that document and draws rooms (orchestrator desk, builders, reviewers, test lab, GPU room). Each worker shows its state (busy, idle, stopped, hot), with progress bars and a live event feed. Anyone the owner shares it with sees it update.

**Machine metrics.** GPU temperature, clock and memory for the Sparks come from [sparkDash](https://github.com/MiaAI-Lab/sparkDash) (Apache 2.0), run watch-only on the local network.

## The rules

A dashboard that can change things, or that leaks details, is a risk rather than a help. Three rules keep it safe and accurate:

- **The snapshot never changes anything on any machine.** It only reads.
- **The page never shows keys, addresses or security details.** Treat a shared page as public.
- **The orchestrator updates its own row from a status file,** so a 15-minute sync does not overwrite what it wrote by hand.

## Example JSON

A small example with fake values, to show the shape:

```json
{
  "progress": { "overall": { "done": 12, "total": 40 },
                "release_blocking": { "done": 3, "total": 8 } },
  "factory": [
    { "name": "Builds", "who": "Grok via Cursor", "count": 3, "unit": "rounds today",
      "state": "busy", "note": "feature-x slice-3" }
  ],
  "entities": [
    { "name": "Orchestrator", "room": "desk", "state": "busy",
      "doing": "reading slice-2 Linux log", "facts": ["heartbeat ok"] },
    { "name": "DeepSeek", "room": "gpu", "state": "busy",
      "doing": "review bugfix-y r2", "facts": ["boards under the cooling gate"] },
    { "name": "Linux box", "room": "test-lab", "state": "idle",
      "doing": "", "facts": ["last receipt green"] }
  ],
  "events": [ "09:02 ended: VERDICT feature-x-slice-2-r3 gemini PASS" ],
  "board": { "todo": ["feature-x slice-3"], "doing": ["bugfix-y"], "done": ["feature-x slice-2"] },
  "library": [ { "title": "Standing brief", "href": "#" } ],
  "people": [ { "name": "Owner", "state": "away", "note": "one decision waiting" } ]
}
```

## Build your own

You do not need to write the page by hand; Claude can build it. For the local-first version, ask: "Write a read-only snapshot script that collects my alert log, job queues and machine status into this JSON shape and writes it atomically to ~/office/state/dashboard.json, and a single static index.html that reads it every minute and draws my lab as an office." Then schedule the script and serve the folder on 127.0.0.1 or your [Tailscale](https://tailscale.com) address.

For the optional hosted view the order matters, because the page needs somewhere to read from before the snapshot has somewhere to write:

1. **Ask Claude to make an artifact page with a database:** "Make a private artifact page that shows my lab as an office. Give it a database, and read one document, collection `office`, document `state`, with the sections progress, factory, entities, events, board, library and people. Draw rooms for the orchestrator, builders, reviewers, test lab and GPU room."
2. **Ask it to write a read-only snapshot script** that collects your alert log, job queues and machine status into that JSON shape, and prints it. Run it by hand and check the output contains no addresses, keys or private paths.
3. **Add a scheduled task** that runs the snapshot every 15 minutes and writes the result into the page's database with a version check.
4. **Open the page on your phone** and check it updates.

> **Your choice:** 15 minutes matches the heartbeat and costs little. Faster updates feel more live but add load and writes for little gain. Share the page only with people who need it, and keep it private by default.

Next: [16 · Heat and power](16-heat-and-power.md)
