# Templates

Starting files to copy into your own office folder and adapt. Fill in the parts in brackets.

| Template | What it is for |
|---|---|
| [first-prompt.md](first-prompt.md) | The first message that turns a Claude Code session into your orchestrator |
| [STANDING-BRIEF.md](STANDING-BRIEF.md) | The rules the orchestrator reads every session: what it may do alone, the merge rule, what needs your yes |
| [STATE.md](STATE.md) | What is running now, open pull requests, pending decisions: read first after any restart |
| [NEXT-UP.md](NEXT-UP.md) | The ordered list of next jobs, so no worker waits for a decision |
| [lab.env](lab.env) | Every setting the scripts read, with defaults (no keys: those stay out of files) |
| [claude-settings.json](claude-settings.json) | Claude Code permissions that let routine work run overnight without prompts, while pushes and deletions stay gated |
| [owner-brief.md](owner-brief.md) | For the agent that owns one goal from start to proof: what done means, rules for every owner, how reviews end (chapter 22) |
| [spec-template.md](spec-template.md) | One builder job: the goal, the rules, the rows that must go red without the fix, how to report |
| [design-preflight.md](design-preflight.md) | Before a build: a different-family reviewer writes the best implementation, which goes into the spec |
| [builder-preflight.md](builder-preflight.md) | The checklist every builder runs before it reports done |
| [review-prompt.md](review-prompt.md) | The strict review prompt: claims, break attempts, findings by severity, one verdict line |
| [grader-prompt.md](grader-prompt.md) | Grading whether a milestone check is truly closed |
| [checks-ledger.md](checks-ledger.md) | The list of checks that define done, and their evidence |
| [goals.json](goals.json) | The goals and systems that [goals-table.py](../scripts/goals-table.py) checks |
| [goal-result.json](goal-result.json) | What one test on the installed product writes down: the commit, the test that ran, every fact it saw |
| [ci-workflow.yml](ci-workflow.yml) | A reference GitHub Actions workflow: one required check, safe caches, cancel on failure |
