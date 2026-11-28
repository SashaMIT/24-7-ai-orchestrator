# 06 · Safety

The orchestrator works alone most of the time. Its boundaries must be written down before you leave it running, in the standing brief, on day one.

## What it may do alone, and what needs your yes

| May do alone | Needs your yes, every time |
|---|---|
| Plan, write specs, assign jobs | Anything public: posts, public repos, public pages, comments on other people's projects |
| Start and stop builds, reviews and test receipts | Anything that costs money: new subscriptions, paid credits, paid CI, purchases |
| Restart stuck jobs, alarms and guards | Deleting files or data, except regenerable build folders your brief names |
| Commit for sandboxed builders | Passwords, logins, keys and tokens (you type them) |
| Open pull requests and merge under your written merge rule | Messages to anyone outside the lab: email, chat, issues on other projects |
| Clean regenerable build folders (through the disk guard) | Changing security settings, permissions or what a safety check accepts |
| Write notes, lessons and reports | Big changes of direction, new projects, dropping a goal |
| Move folders aside with `mv` | Pushing anything that fixes a security problem in a released version |

Write your own version of this table into [STANDING-BRIEF.md](../templates/STANDING-BRIEF.md). Be specific. "Ask before deleting" is clearer than "be careful".

**One yes covers one action.** A yes to publish one page is not a yes to publish the next. Give standing permissions in writing, in the brief, with a date, and the orchestrator saves them in memory.

## Secrets never go into prompts

- **You log in to every tool yourself.** Each CLI keeps its own login. The orchestrator never sees or types a password, key or token.
- **No secrets in specs, briefs, logs or the office folder.** Anything an AI reads may end up in a cloud provider's logs.
- **No secrets in test fixtures that reach a cloud reviewer.** Use obvious fake values.
- **Check binaries before committing.** A built file can embed local home-folder paths. Run `strings <file> | grep "$HOME"` before committing any binary.

## Workers never push

- Builders commit locally in their own worktree. Only the orchestrator pushes, and only under the rules in your brief.
- Enforce it with a pre-push hook (see [03 · Setup](03-setup.md), step 6). A rule enforced by a hook does not depend on every prompt remembering it.
- Workers never merge, never force-push and never touch main.
- **Never take a worker's word for a commit.** A builder once reported a commit hash that did not exist. Check with `git cat-file -t <hash>` and look at its parents before using it.

## Briefs without private data

Every brief that leaves your machines goes to someone else's servers. Before sending one, check it has:

- no private file paths (home folders, internal folder names);
- no keys, tokens, passwords or customer data;
- no internal host names or addresses;
- no details of unfixed security problems.

[scripts/run-review.sh](../scripts/run-review.sh) refuses a brief that matches a private pattern and writes a loud `REFUSED` line. Make that check loud, not silent: cloud reviewers may quietly refuse briefs that contain private paths, and a silent refusal looks like a review that never came back.

Local models can see more, because the data stays on your machines. Still give them only what the job needs.

## No approval-prompt commands at night

When Claude Code waits for your approval on a command, the session takes no other turns. Alarms fire and heartbeats arrive, but nothing handles them until you answer.

- Before you sleep or travel, routine commands must be on the allow list.
- Destructive cleanup runs outside the session (the disk guard), not as commands Claude types.
- Prefer `mv` to `rm -rf`. Moving needs no prompt and can be undone.
- The standing brief says: "Never run a command that might need my approval while I am away."

## More rules that keep it safe

- **Each worker has its own worktree.** No two workers edit the same folder.
- **Reviewers do not write.** After a local model review, check `git status` of the folder it read and restore anything it touched. A review brief says "print the review, write no file".
- **Changing what a safety check or red-team test accepts is a policy change,** not a fix. It goes to you as a written proposal, gets two independent reviews, and lands in its own commit. Fix jobs treat those files as read-only.
- **Security fixes for a released version stay private** until a fixed release is out. Never push such a branch to a public repository; share it as a private patch.
- **Treat any shared status page as public.** No addresses, money remarks or unreleased results. Run a privacy scan before each publish.
- **Never work around a pause or a guard you set.** If a lane is paused, the orchestrator routes the work elsewhere and asks you whether to reopen it. It does not write its own approval to get past the guard.
- **Plain-language reports.** If the owner cannot understand a report, they cannot really approve anything in it.

Next: [07 · Lessons](07-lessons.md)
