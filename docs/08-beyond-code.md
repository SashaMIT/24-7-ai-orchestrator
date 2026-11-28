# 08 · Beyond code

People asked whether this works for business tasks. It matters because most of the value in this setup is the discipline, not the code: written briefs, independent checks and a human yes. That discipline carries over. The checks are weaker, though, so here is an honest take.

## The pattern, without the code

Any work where one AI's mistakes could slip through benefits from the same shape. Strip out the code and the factory is:

1. **A written brief:** what, why, what "good" looks like, and the limits.
2. **One AI does the work.**
3. **Two other AI families check it,** with a strict checklist.
4. **An objective check where one exists:** sources, numbers, a test, a rule.
5. **A human yes before anything leaves the building.**
6. **Lessons written down** so the next run is better.

The orchestrator, the alert log, the heartbeat, the idle alarm and quota pacing all work the same way. Private material is the natural work for local models, because it never leaves your network; frontier models take the hard judgement calls.

> **Your choice:** which work goes local. Anything with customer data, contracts or finances is a strong candidate. Start with one kind of work and check the local model's output against a frontier model's before trusting it.

## Where it fits

The pattern fits best where a mistake is costly and an independent check is possible. These four kinds of work qualify, and the table shows what each role does in each:

| Work | Builder does | Reviewers check | Objective check | Human yes |
|---|---|---|---|---|
| **Research** | Gathers sources and writes a summary with citations | Is every claim backed by a cited source? Is anything important missing? | Open each cited source and confirm it says what the summary says | Before the findings drive a decision |
| **Content** | Drafts a post, page, email or report from your notes | Accuracy, tone, anything that could mislead or embarrass | Every number and name checked against its source | Before anything is published or sent |
| **Operations** | Sorts an inbox, drafts replies, builds a weekly report from data | Did it miss or misread anything? Is the tone right? | Totals reconcile with the source data | Before any reply is sent or record changed |
| **Analysis** | Runs the numbers and writes up what they show | Are the methods sound? Are conclusions stronger than the data? | Re-run the calculation independently | Before it is shared |

## What is different from code

Code has an advantage business work lacks: a test suite that says pass or fail. Without it, the other safeguards have to carry more weight:

- **There is no test suite.** Code has a hard pass or fail. Most business work does not. Reviews catch a lot, but reviews alone also passed broken code in the owner's lab. Without tests, the human check matters more, not less.
- **Facts need sources.** Ask for a citation for every claim, and have a reviewer, or a script, open each one. AI models can state wrong things confidently.
- **Anything external needs your yes.** Emails, posts, replies to customers, changes to records. The safety rules in [06 · Safety](06-safety.md) apply unchanged.
- **Private data stays local.** Customer data, contracts and finances are exactly the work to keep on local models. Cloud reviewers get only what they need, scrubbed of private details.
- **Size still matters.** One report, one page, one batch of replies per job. Large jobs go round in circles here too.

## A small first setup

Trust in a new kind of work has to be earned run by run, so start with one task and a tight checklist:

1. Write a standing brief for one kind of work, for example "weekly market research summary".
2. Give a builder the job with a brief that demands citations for every claim.
3. Have two other families check it against a checklist: every claim cited, every citation real, nothing important missing.
4. Read the result yourself before using it.
5. After each run, add what went wrong to `LESSONS.md` and to the brief.

Run it for a few weeks before trusting it with anything more. The orchestrator can do a lot, but it cannot make a judgement call safe without a check behind it.

Back to the [README](../README.md).
