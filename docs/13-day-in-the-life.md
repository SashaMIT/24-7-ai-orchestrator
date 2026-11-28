# 13 · A day in the life

Rules and scripts are easier to understand when you see them work together. This is a made-up but realistic day, to show how the pieces fit. All names are placeholders: feature-x is a feature split into slices (slice-1, slice-2, slice-3), and bugfix-y is a small fix. The line formats are examples; the template scripts use `ended: KIND name result`, and any fixed shape works as long as every job writes one.

## 09:00 · The heartbeat

Every 15 minutes the heartbeat check runs. This morning it prints:

```
ACTION idle-worker: deepseek has no running job
ACTION alarm-down: idle-alarm is not running (restart it with the background-task feature)
ACTION unhandled-alerts: 4 new lines since last handled
```

The orchestrator handles them in order: alarm first, then the unread alerts, then the idle worker.

## 09:01 · The alert log

The four unread lines, from overnight and early morning:

```
06:42 ALERT Gemini review feature-x-slice-2-r3 ended: VERDICT: PASS
07:15 ALERT DeepSeek review feature-x-slice-2-r3 ended: VERDICT: HOLD (1, L1 comment wording)
08:20 ALERT Studio receipt feature-x-slice-2 ended: passed 6918 failed 0
08:51 ALERT STOP feature-x-slice-2: Linux run not clean
```

## 09:02 · The orchestrator's reply

In the session (and on your phone), three lines:

> Slice-2 of feature-x has two passing reviews (the HOLD is a Low only) and a green Mac run, but the Linux run is not clean, so it does not merge yet. I am reading the Linux log now and will start a fix round if the failure is ours. [DeepSeek](https://huggingface.co/deepseek-ai) was idle; I gave it the review of bugfix-y and re-armed the idle alarm.

## 09:20 · What it found

The Linux log shows one test failing on code that only builds on Linux. The orchestrator:

1. Writes a fix spec for slice-2, round 4, listing the one failure.
2. Starts the builder slot, filled here by [Grok](https://x.ai) via [Cursor](https://cursor.com/cli)'s agent CLI, on it.
3. Removes the round 3 review still queued on the local model, since round 4 replaces it.
4. Notes the lesson: "run the Linux lint before the Mac receipt when a change touches Linux-only code".

## 12:30 · The update on your phone

What the owner reads, in plain words:

> **Feature-x, slice 2.** What: the second of three pieces of feature-x, adding the settings screen. Why: slice 3 and the release both need it. Where: both reviews passed and the Mac tests are green, but one Linux-only test failed. A fix is built and under review; I expect it in the merge queue this afternoon.
>
> **Bugfix-y.** What: stops the export from timing out on large files. Why: a customer-facing failure. Where: built, one review passed, second review and test runs going now.
>
> **Machines:** all busy. Gemini is within today's share. Nothing needs your decision.

## 15:10 · A decision for you

> **Need your yes:** the bugfix-y change adds one new dependency. It is small and widely used, and its licence allows business use. Shall I go ahead? If not, I will write the code without it (about a day longer).

The owner answers "yes" from their phone. The orchestrator saves the decision as a memory note with the date.

## Overnight

| Time | What happens |
|---|---|
| 22:00 | Night preflight: alarms running, heartbeat reaching the session, disk above the floor, every machine answers ssh. Orchestrator reports "ready for the night". |
| 22:05 | Slice-2 round 4 merged earlier in the evening. Builder starts feature-x slice-3. DeepSeek reviews bugfix-y's final round. |
| 23:40 | `ended: BUILD feature-x-slice-3-r1 cursor DONE`. Alert watcher wakes the orchestrator. Compile check passes; two reviews and two receipts start. |
| 00:15 | Heartbeat: `ACTION disk-low: 31 GB free (floor 40)`. The disk guard, running outside the session, cleans two idle build folders. No approval prompt involved. |
| 01:30 | Gemini review of slice-3: `HOLD (1, M1 missed caller)`. The orchestrator checks the finding against the code, confirms it, and starts fix round 2. |
| 02:10 | Mac receipt for bugfix-y: green. Linux receipt: green. Both reviews passed. Pull request opened; CI green; it enters the merge queue. |
| 02:55 | Bugfix-y merged. Orchestrator checks main's CI after the merge: green. |
| 03:20 | Idle alarm: the Linux box has nothing queued. Orchestrator queues a receipt of current main as a fresh baseline. |
| 04:45 | Slice-3 round 2 done. Reviews and receipts start again. |
| 07:30 | Slice-3 round 2: both reviews pass, Mac green, Linux green. Pull request opened. |
| 08:00 | Morning summary on the owner's phone: bugfix-y merged; slice-3 in CI; nothing blocked; one decision waiting (none today). |

The owner's part of the night: none. Their part of the day: one yes and a few minutes of reading.

Next: [14 · Power](14-power.md)
