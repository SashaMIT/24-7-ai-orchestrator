# Checks ledger

<!--
TEMPLATE. Progress you cannot count is progress you cannot defend, and a vague goal can
never be finished. This ledger turns each milestone into checks with exact, testable
wording, and records when a separate grader booked each one and on what evidence.
The orchestrator keeps it current; the three counters at the top feed the dashboard.
See docs/17-mission-to-merge.md.
-->

## Counters

| Counter | Booked | Total |
|---|---|---|
| Overall | [n] | [n] |
| Real-product (proven on the real product path, not only a test harness) | [n] | [n] |
| Release-blocking still open | [n] | |

## Vague goal vs testable check

A goal you cannot test turns into endless argument. Rewrite each one until a single piece of evidence can prove it:

| Vague goal | Testable check |
|---|---|
| "Make sign-in secure" | "A sign-in token used after logout is refused with 401, on the real sign-in path, with a test that fails if the logout step is removed." |
| "Support Linux" | "The full test suite passes on x86_64 Linux at the release commit, with no tests skipped beyond the written skip list." |
| "Faster start-up" | "Cold start to first response is under [N] seconds, median of 5 runs, measured with [method] on [machine]." |

## Milestone: [name]

| ID | Check (exact wording) | Owner | Release-blocking | Real-product path | Status | Still missing | Booked on | Evidence | Grader |
|---|---|---|---|---|---|---|---|---|---|
| [M1-1] | [exact, testable statement] | [one name] | yes / no | yes / no | open / in progress / booked | [one line] | [date] | [PR link, receipt commit, test names] | [grader run id] |
| [M1-2] | | | | | | | | | |

## Rules

- A check is booked only by the grader (templates/grader-prompt.md), against its exact wording. A merged pull request alone books nothing.
- Every open check has one owner and one line that says what is still missing. A check without an owner is not in progress.
- A check about something a person does with the product is booked only when `scripts/goals-table.py` shows its goal as closed: every system passed at one commit on main, on the installed product.
- A booked check can open again. When the table prints `REOPENED`, change the counters the same hour and say so.
- A check has as many legs as its wording names. List every leg; book only when all are proven.
- If the wording turns out to be wrong, change it in a dated note below, never silently.

## Wording changes

- [date]: [ID] [old wording] became [new wording], because [reason].
