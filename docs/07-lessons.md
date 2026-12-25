# 07 · Lessons

A mistake you do not write down, you make again, usually at 3 a.m. Each lesson here cost the owner's lab hours, sometimes a whole night, while running around the clock for weeks. The habit that stops a repeat is simple: **every waste becomes a written rule or a small tool the same day.** Keep your own `LESSONS.md` and add to it every time something goes wrong.

The lessons are grouped by theme. Each one starts with what happened, because the story is what makes the rule stick, and ends with what we do now.

---

## 1. Keeping the orchestrator awake

If the orchestrator is not awake and listening, nothing else in the lab matters. These lessons are about the ways it went deaf.

**One approval prompt froze the lab for six hours.**
What happened: at 3 a.m. the orchestrator ran a cleanup command that needed the owner's approval. While a command waits for approval, the session takes no turns, so every alarm and heartbeat queued up unanswered until the owner woke.
What we do now: never run anything that might prompt while the owner is away. Cleanup runs in the disk guard, outside the session. Folders are moved aside with `mv`, which needs no prompt.

**A heartbeat ran all night and woke nobody.**
What happened: the scheduled heartbeat ran hundreds of times, but its replies went to its own session, not the orchestrator's. It looked like a safety net and was not.
What we do now: test that every alarm and heartbeat actually reaches the orchestrator before relying on it. Stop a worker on purpose and check you are woken.

**Alarms started in the background with `&` woke nobody.**
What happened: alarms restarted as detached shell jobs exited without notifying the session.
What we do now: start alarms only with [Claude Code](https://github.com/anthropics/claude-code)'s background-task feature, and re-arm the alarm that fired in the same turn, every time.

**A dead lock stopped the whole night.**
What happened: a cloud builder's service dropped at 3 a.m. Its job died while holding a folder-based lock. Every other job waited on that lock until 8 a.m.
What we do now: use kernel locks (`lockf`, `flock`) that release when the holder dies. Any other lock is cleared only if its process is gone.

**A guard did not come back after a reboot.**
What happened: a heat guard started by hand stayed off for four days after a crash and restart, and nobody acted on the "not running" status.
What we do now: anything that guards the lab runs as a launch agent or system service. The heartbeat checks it is running.

---

**Side work let the alarms lapse for six hours.**
What happened: while the orchestrator spent an afternoon on a non-code task with the owner, the alert watcher fired once and was not re-armed, and the recurring heartbeat had quietly expired (scheduled tasks in a session end after a fixed number of days). Two finished builds and three review results sat unread for six hours.
What we do now: re-arm every alarm in the same turn it fires, whatever else is going on; keep a recurring heartbeat as the backstop and note its expiry date in STATE.md so it is renewed before it lapses.

## 2. Evidence beats opinions

Reviewers and builders both sound confident when they are wrong. Only evidence at the exact commit settles a question, and these lessons show how evidence itself can mislead.

**Two reviewers passed a change that broke two tests.**
What happened: both reviews said PASS. The full-suite run then found two failing tests in another part of the code.
What we do now: reviews never replace the receipt. No pull request opens before a full-suite run at the exact commit.

**A fix that "passed 30/30" was rejected.**
What happened: a fix for a flaky failure passed 30 runs in a row. A reviewer showed it could not have fixed the real failure. Passing runs showed the failure did not happen in those runs, not that its cause was gone.
What we do now: a fix must prove its cause. Show the failure happening, show why, show the fix removes that cause. A fix for a platform-specific failure is proven on that platform.

**"All passed" meant only the tests the builder chose.**
What happened: builders ran narrow test filters and reported all green, while other tests that read the same files failed.
What we do now: specs require the whole module, and receipts run the whole suite. Never a name filter.

**A test filter that matched nothing passed.**
What happened: a test name was misspelled in the filter, so zero tests ran and the result showed as a pass.
What we do now: run new tests by exact name and check the count. Check every receipt's count is the size you expect.

**Four "passes" ran zero tests.**
What happened: a test machine's disk filled, the compiler died, and the comparison script reported "no new failures" because nothing had run.
What we do now: the receipt script marks a run INCOMPLETE below a minimum number of results. A suspiciously fast whole-suite run is a red flag: read the log.

**A builder said "lint green" on code that did not compile.**
What happened: the report claimed checks passed; the code used a name defined nowhere. Two reviewers had already started reading it.
What we do now: a compile check runs on the committed head before any review or receipt starts.

**A pipe hid a failure.**
What happened: a command piped into `tail` exited 0 because `tail` succeeded.
What we do now: `set -o pipefail` in every script, and receipts record the exit code of every step.

**Compiling is not testing.**
What happened: a port to a new platform compiled cleanly, but a real run on that platform failed a large share of the tests.
What we do now: every platform gets a native test run, not just a compile check.


**Wall clocks step backwards on a loaded machine.**
What happened: on a heavily loaded machine the wall clock stepped backwards during a test run, which makes any timing measured with it unreliable.
What we do now: each test-run log records a steady clock against the wall clock, and timing failures from a loaded run are suspect until a quiet rerun confirms them.

**Skipping tests quietly can hide a real failure.**
What happened: some tests cannot run on a given machine (for example ones that need a live external node). Skipping them by hand, run by run, risks skipping a real failure along with them.
What we do now: a short written skip list per machine, used unchanged on every run and reviewed whenever it changes, so a skip never hides a real failure.

---

## 3. Reviewers

Two reviews are only as good as the reviewers and the briefs they get. These lessons are about reviews that looked fine and were not.

**Different families catch different things.**
What happened: across many rounds, each reviewer family caught serious faults the others passed.
What we do now: two families other than the builder's review every change. Security-sensitive changes always get two.

**One PASS does not cancel a specific HOLD.**
What happened: one reviewer named a concrete fault; another said the same code was fine.
What we do now: the orchestrator checks the named fault against the code before booking either verdict.

**Some reviewers are too lenient.**
What happened: one model passed almost everything.
What we do now: test every reviewer prompt against changes with known bugs. Use the strict prompt in [review-prompt.md](../templates/review-prompt.md). A reviewer that still misses known bugs is an extra reader only.

**Cloud reviewers silently refused briefs with private paths.**
What happened: briefs that named private folders were refused without any error, so three reviews never ran.
What we do now: briefs carry no private paths, and the review script turns any refusal into a loud `REFUSED` line.

**Reviewers judged files, not the change.**
What happened: some reviewers ran in a read-only mode with no shell, so they could not run git and reviewed the files as they stand.
What we do now: every brief includes the commit log, the diff stat and the full diff. A review that says it "could not run git" is re-run with the diff attached.

**Reviewers cite the wrong line.**
What happened: reviewers named functions at line numbers that belonged to other functions. The finding was sometimes right, the citation wrong.
What we do now: re-read any cited line before copying it into a fix spec.

**A local model wrote only the header of its report.**
What happened: long reviews hit the model's output limit (its thinking counts toward it) and ended with only a title written, yet exited "successfully".
What we do now: review briefs ask for the findings first and the long tables last, a review whose last line is not a verdict is booked NO-VERDICT and rerun, and big reviews become delta reviews after one full pass. Builders, who do write files, get the same idea as their first line of work: create `.build-report.md` now and append as you go.

**A read-only reviewer edited files.**
What happened: a local model told not to edit anything renamed the builder's report and wrote its own.
What we do now: after every local review, check `git status` and restore anything touched. Briefs say "print the review, write no file".


**Two full reviews for every docs fix waste quota.**
What happened: giving test-only and docs-only changes the same two-family review as product code spends review quota where the risk is low.
What we do now: changes with no code that runs in the product merge on one reviewer plus green CI. Product code keeps two reviewer families and full test runs, so the bar stays where it matters.

---

### Give each split job its own review brief
One job was split in two, and both halves kept the original brief, which named the other half's branch. Both reviewers held the second half three times for a problem that lived in the first.
What we do now: when a job is split, each part gets its own review brief and its job file points at it.

### Cloud reviewers refuse private paths in build tasks too
A cloud builder refused a task because it named a file on the orchestrator's disk, and a reviewer could not plan because the design file was invisible to it.
What we do now: paste the needed design text into the task and the review brief; never name a private path.

## 4. Size and convergence

A lab can be busy all week and close nothing. These lessons are about why work stopped converging, and how it was made to converge again.

**Big changes go round in circles.**
What happened: in one week about 110 builds closed few goals. Branches had grown past their limits, every review read the whole growing branch and found new faults, and eight to ten lanes ran at once.
What we do now: about 250 product lines per change, at most about four lanes, delta reviews, and stacked pieces that merge on their own.

**A new moving part in a fix round costs a round.**
What happened: a fix that added a background restart brought new faults three rounds running.
What we do now: when a fix needs a new mechanism, first ask whether a simpler static rule removes the need.

**A piece was built twice.**
What happened: a plan written from main listed a piece as "remaining" when an open pull request already was that piece.
What we do now: before assigning, list the open pull requests for the same goal.

**A stacked piece re-created fixed bugs.**
What happened: a piece was stacked on an old head of its base, so it rebuilt bugs the base had just fixed.
What we do now: refresh a stack from the bottom with each base's newest head before building the next round.


**Fix rounds that never converge.**
What happened: one change went through dozens of fix rounds, because each round added machinery that created new faults in the same area.
What we do now: after about three rounds that each find new faults in the same area, stop. Simplify the design or split the change, and only then continue.

**The trusted core grew quietly.**
What happened: small additions to the trusted core of the product added up across several changes, and nobody saw the total until it was large.
What we do now: a core-size budget. The core may only grow by raising a written budget in the same pull request, and that pull request names the plan to shrink it again. Moving code out of the core (for example OS-specific code) is its own series of small pull requests.

---

### A flaky-test fix that needs product changes needs a design first
A "fix one timing-sensitive test" job turned into six rounds: each round fixed the last findings and the reviewers found a new edge case in the same code path.
What we do now: if a test fix needs product changes, write a short design for the whole path (every outcome, every audit record, every retry) and have the reviewer plan against it before building.

## 5. Machines and networks

Most machines that looked broken were not. These lessons are about telling a real failure from a false alarm.

**Machines with a new address look crashed.**
What happened: the router gave a NAS a new address. A loop that checked only the old one reported it down for seven hours, and copies sat idle.
What we do now: reserve fixed addresses, and before saying "down", search the network for the machine by its ssh host key.

**Asleep is not down, and ping is not a probe.**
What happened: one machine blocked ping and was reported down for three hours. Two others were simply asleep.
What we do now: probe with ssh and a short timeout. Check sleep settings on every lab machine.

**Two heavy jobs on one machine gave false failures.**
What happened: two full test suites on one machine failed tests that passed when run alone.
What we do now: one heavy job per machine, enforced by a lock. A failure from an overlapping run gets one solo rerun before anyone debugs code.

**Too many builders slowed everything.**
What happened: nine or ten builders at once pushed the orchestrator host into heavy swapping, and every build slowed.
What we do now: cap parallel builders (six on the owner's host) and cold builds (three). End a builder as soon as its work is committed.

**An app update cut a tool off the network.**
What happened: after an update, an agent tool could no longer reach a local model server, while ssh and curl still could.
What we do now: after any app or OS update, send a one-word prompt to every endpoint.

---

## 6. Queues, locks and processes

Background jobs that overlap, duplicate or wait on the wrong thing silently waste hours. These lessons are about keeping one job per slot.

**Duplicate runs, and watchers starting runs in the same minute.**
What happened: several watchers each waited for a machine to be free, then all started runs at once. Earlier, five copies of one test blocked each other for four hours.
What we do now: every heavy run goes through a lock (`lockf`), so runs queue. Before re-running, check nothing is already running.

**`pgrep -f` matched itself.**
What happened: waiters that searched process lists for a script name matched their own command line, or another waiter's, and waited forever.
What we do now: wait on a process id or a lock, never on a name search.

**A broad kill stopped every builder.**
What happened: `pkill -f "cargo clean"` killed every builder, because each builder's command line held its whole prompt, which said "never run cargo clean".
What we do now: never `pkill -f` on a phrase. Look up the process id and stop that one.

**Editing a running script broke it.**
What happened: a shared script was edited while a copy was running. Bash reads scripts as it goes, so the running copy read nonsense.
What we do now: write a new file and `mv` it over the old one.

**A single-lane queue backed up with stale reviews.**
What happened: every new round left the previous round's review queued on the local model, and current reviews waited hours behind twelve stale ones.
What we do now: when a round replaces another, remove its queued review in the same turn.

**Killing a chain left its children running.**
What happened: stopping a waiting script left the build it had started running as an orphan, holding a lock that froze other builds for 90 minutes.
What we do now: stop children with the parent, then check the lock is free.


**Two watchers for one pull request started the same test run.**
What happened: a watcher was re-armed while the old one was still alive. Both started a full test run in the same minute, writing to one log.
What we do now: one watcher per pull request, always. When re-arming a watcher, stop the old one and its background steps first.

---

**A leaked test process held a remote run open for ten hours.**
What happened: a test on the Linux machine started a deliberately endless helper process to check a refusal, and the helper outlived its test. It kept the run's output pipe open, so the run never finished and every job queued behind it waited. The heartbeat saw a job "running" and raised nothing.
What we do now: every remote run has a per-command time cap and kills its whole process group when it ends, and the heartbeat flags any remote run whose log has not grown for an hour, then checks the machine for long-running leftovers before anything else.

### One-off jobs starve behind a shared test queue
A short measurement waited over an hour for a Linux lane, because the shared test queue took the lane back the moment each run ended, while the one-off job only checked every 15 seconds.
What we do now: the lane lock takes a poll interval, and one-off jobs check every second, so they get the lane at the next gap.

## 7. Disks

A full disk breaks builds in confusing ways and makes empty test runs look like passes. These lessons are about keeping space without deleting the wrong thing.

**Disks fill fast from build folders.**
What happened: per-change build folders of several gigabytes each filled the orchestrator host to a few hundred megabytes free.
What we do now: a disk guard with a floor, and builders' folders cleaned as soon as their work is committed and checked.

**The cleaner removed folders in use.**
What happened: the disk cleaner judged folders idle by command lines, but build tools often run without naming their folder. It cleaned folders mid-test.
What we do now: skip any folder written to in the last 15 minutes or open by any process.

**An archive job removed a main repository.**
What happened: a cleanup of old work folders removed a repository whose `.git` folder held the history of hundreds of linked worktrees. It was restored from a verified backup.
What we do now: never remove a folder whose `.git` is a directory, and back up to the NAS before any cleanup.


**A Linux build box in WSL filled the Windows drive.**
What happened: the WSL virtual disk grows with every build and never shrinks on its own. It filled the Windows drive three times in four days, and once made WSL go read-only in the middle of a build.
What we do now: old build folders are cleaned after every merge, and a pre-flight refuses a run below 30 GB free. Recovery: `fstrim` inside WSL, then `wsl --shutdown`, then compact the virtual disk read-only with `diskpart`. See [12 · Recovery runbook](12-recovery-runbook.md#a-wsl-build-box-filled-its-disk).

---

**The disk guard failed silently for a day.**
What happened: the guard ran its clean-up from a folder that a later tidy-up archived. Every clean-up then failed, and the guard hid the error, so free space fell to 10 GB while it reported nothing.
What we do now: a guard logs its own failures loudly, never sends them to /dev/null; any script that removes folders first checks no running tool still points at them.

**A rerun into the same backup file mixed two copies.**
What happened: a backup streamed to the NAS was stopped and rerun into the same file name. Stopping the local side did not stop the writer on the NAS, so both runs wrote into one file and every entry appeared twice. The file-by-file check caught it and nothing was deleted.
What we do now: write each attempt to a fresh file name, check for leftover writers on the far side, and delete originals only after a file-by-file match.

## 8. Sandboxed builders

Sandboxes make builders safer and also stop them doing ordinary things. These lessons are about working with those limits instead of around them.

**A sandboxed builder cannot commit or reach other machines.**
What happened: a builder's sandbox made git metadata read-only and blocked network sockets. It could not commit, and tests that open sockets failed by the hundred.
What we do now: the orchestrator commits for sandboxed builders and runs socket tests outside the sandbox.

**Asked to merge main, a sandboxed builder copied files instead.**
What happened: unable to run git, the builder pasted main's changes in as loose edits, which would have reverted other work.
What we do now: the orchestrator does every merge before a builder's round. Specs never ask a sandboxed builder to merge.

**A builder lost three hours of uncommitted work.**
What happened: a cloud builder's connection dropped with a large uncommitted change.
What we do now: specs say "commit each finished item", and the build wrapper saves a patch of the worktree regularly.


**A sandbox hid which checks really passed.**
What happened: a builder's sandbox blocked commits and network, so tests that need network could not run properly inside it, and its report could not show whether they passed.
What we do now: the orchestrator runs the blocked checks itself (for example the socket tests), then commits for the builder. A check the sandbox could not run is never counted as passed.

---

## 9. CI and main

Main is shared by every change, so one problem there spreads to all of them. These lessons are about keeping main green.

**Main went red and every PR inherited it.**
What happened: two PRs each passed alone and broke main together. Nobody checked main's CI after the merges, so every later PR failed for 90 minutes.
What we do now: check main's CI after every merge. When a PR fails a test it does not touch, check main first.

**A new security advisory froze every merge.**
What happened: a newly published advisory for a dependency failed the audit step on every PR at once.
What we do now: a nightly audit of main, so the fix is ready before PRs start failing.

**Repeated flakes were rerun instead of fixed.**
What happened: the same infrastructure step failed on three PRs in one morning.
What we do now: when the same failure hits twice, look at the step and fix its cause.

**Pushes starved the merge queue.**
What happened: several pushes at once filled the CI runners, and a PR in the merge queue waited an hour.
What we do now: hold other pushes while a PR is in the merge queue.


**A merge with main compiled alone and broke together.**
What happened: one pull request added two fields to a settings struct while main added a new place that builds that struct. Each side compiled; the merged result did not, and CI failed.
What we do now: when CI fails right after a merge with main, check the merged tree first, not the branch alone.

**A late serious finding arrived while the change was in the merge queue.**
What happened: an extra review found Highs in two changes that were already in the merge queue.
What we do now: a queued pull request is not merged yet, so a High there is treated exactly like a High in review. Both were pulled from the queue before they landed.

**A fork drifted from its parent unnoticed.**
What happened: work built on a fork can fall far behind the parent project, and a late sync brings a pile of conflicts at once.
What we do now: a weekly read-only drift check against the parent: commits ahead and behind, and files that would conflict, so a sync never surprises us.

---

### The slow part of a merge may be a runner you are waiting for, not a test
Moving the Linux test job to our own machine did not shorten the merge queue: one macOS job waited two hours for a hosted runner, because the plan's macOS limit is shared across the whole organisation and our own pull-request checks used the same slots.
What we do now: time each merge-queue job, including its wait before it starts, and move the job that is actually waiting (here, a throwaway macOS VM on our own Mac).

### "Same compiler" does not mean "same bytes" across hosts
A WebAssembly build gave different bytes on macOS and Linux with the same pinned compiler and path remapping, because the build tool mixes the host into its internal hashes. A release step that requires one identical file from every build machine would have broken.
What we do now: measure the output on every build host before pinning it, and build files that must be identical everywhere once, on one reference machine, with the others reusing that file.

## 10. Shell pitfalls

Small shell quirks silently changed commands and left jobs that never started. These lessons are about the traps that hit more than once.

**zsh is not bash.**
What happened: commands typed into an interactive zsh shell behaved differently: `"$var:r"` is a zsh modifier that mangled paths, and loops did not split words, so six reviews never started.
What we do now: anything with a loop or `name:value` goes into a `.sh` file run with bash. Write `"${var}:..."` with braces.

**Backticks in a heredoc ran as commands.**
What happened: a spec written with an unquoted heredoc ran the backticked words as commands and silently dropped them from the spec.
What we do now: quote heredocs (`<<'EOF'`) and grep a written spec for key phrases before starting a job.

**A review prompt built by string substitution came out empty.**
What happened: a quote inside a prompt broke a shell string, and the builder ran with no task.
What we do now: write every prompt to a file and pass the file.

**A brief was emptied by its own redirect.**
What happened: a script wrote a brief to the same path it was reading from, so the redirect truncated it first.
What we do now: copy to a temporary file before transforming.

---

**A headless browser asked for the owner's password.**
What happened: a full desktop browser run headless to turn diagrams into images popped a system keychain prompt in front of the owner.
What we do now: render with a headless-only browser build, always with a mock keychain and a fresh profile, so nothing can ask for a password.

### Never put backticks in a job file that is sourced
A job title contained a word in backticks; the job file is read by the shell, so the word ran as a command and the job died before it started.
What we do now: no backticks or `$()` in job files; quote titles plainly.

### Search for the old text before renaming a constant by hand
The orchestrator changed an approval message by hand, and a test elsewhere still checked for the old wording; the reviewer caught it as a High.
What we do now: grep the whole repository for the old text before changing it.

## 11. Reporting

The owner acts on reports, so a wrong report causes wrong decisions. These lessons are about keeping reports true.

**"Closed" was announced too early.**
What happened: the orchestrator told the owner a goal was closed when one merged piece was only one of its three legs.
What we do now: read the goal's record and list every leg before saying "closed".

**Estimated times in logs.**
What happened: a session wrote log times from estimates, not the clock, and the timeline was wrong.
What we do now: every time comes from `date`.

---

### A status board that is not updated lies
The board still said five checks were "waiting on" an advisor whose answers had arrived three days earlier, and the orchestrator repeated it to the owner.
What we do now: refresh the board whenever a decision or answer arrives, and check a "waiting on" claim against the decisions log before reporting it.

### Builder sign-ins expire
A command-line builder's login had expired, so its builds failed at once.
What we do now: the morning check confirms each builder can sign in; when one cannot, its work moves to another builder while the owner signs it back in.

### A builder that ends with its own wording still finished
A builder ended with a free-text status line ("all local checks passed") instead of DONE, and the runner stopped a finished round.
What we do now: only an explicit BLOCKED or FAILED stops a round; any other ending with a real change goes on to the compile check and the reviews.

## 12. Running local models as coders and reviewers

A local model with unlimited tokens is only an asset if you know how far to trust it. These lessons come from using [DeepSeek](https://huggingface.co/deepseek-ai) on the Sparks and GLM on the Mac Studios as builders and reviewers.

**A method refined on one machine moves to the next.**
What happened: the review and build method was refined on the Sparks with DeepSeek first. When GLM arrived on the Mac Studios, the same principles applied without starting over.
What we do now: keep the method (spec, strict prompt, time cap, second family) separate from the model, so a new model inherits it.

**Measure a local model against a trusted one before you give it a review slot.**
What happened: on 25 Nov, GLM was compared with DeepSeek on 16 reviews of the same changes. Both passed 8 and both held 2. Six times GLM passed what DeepSeek held, and never the other way round. With the normal prompt, GLM was too lenient.
What we do now: before a new reviewer counts, run it side by side with a trusted one on the same changes and count the disagreements in each direction.

**A strict prompt helped the lenient reviewer.**
What happened: a prompt that lists every claim the change makes and records a break attempt for each one (feature off and on, a crash between steps, two callers, old and new files, bounds) made GLM find 3 of 3 known faults while still passing the clean case. That is an initial check on four cases, not proof, which is why the re-measurement below matters.
What we do now: that method is in [templates/review-prompt.md](../templates/review-prompt.md), with three rules on top. A PASS that still lists a High, or a Medium in changed lines, counts as a HOLD (run-review.sh enforces this for every reviewer, local or cloud). A local model is never the only strict review family on core code. Each local reviewer is re-measured after about 20 strict reviews.

**Give local models focused jobs.**
What happened: focused reviews and small builds worked well. But 3 of 10 GLM builds timed out at about 90 minutes, and very large reviews stalled.
What we do now: size the job to the model. Small specs, delta reviews after one full pass, and a time cap on every job.

**The builder lane has the same rules, local or cloud.**
What happened: one builder deleted code it should not have touched, and only a check of the removed lines caught it.
What we do now: every builder, local or cloud, gets a written spec, a time cap, a removed-line check (run-build.sh reports `removed=` in its ended line), a review by a different family, and never runs model-written code outside its own folder.

**Heat decides how hard a local box can work.**
What happened: long local jobs on the Sparks overheated the boards until the clock was capped and jobs were limited to one per box.
What we do now: one job per GPU box, a cooling gate before each job, and a clock cap chosen by testing. See [16 · Heat and power](16-heat-and-power.md).

**A builder that runs out of quota looks like a builder that finished.**
What happened: one frontier builder hit its weekly limit overnight. Every queued job for it "ended" within a minute with an empty verdict, and the alert log made that look like normal endings.
What we do now: the heartbeat scans recent builder logs for "usage limit" and raises an action; an empty verdict always means read the log first; and a pause file with an end date stops the idle alarm from nagging about a lane that is out until its reset, while the work moves to another builder.

**One approval prompt at night stops the whole lab.**
What happened: the orchestrator typed a raw delete command to free disk space at 4 am. The harness asked the owner to approve it, the owner was asleep, and the orchestrator waited five hours while finished builds sat unreviewed.
What we do now: routine upkeep (clearing build output, archiving old folders) lives in small reviewed scripts that refuse anything outside their one job, and the orchestrator never types commands that are likely to need approval. If a step truly needs the owner, it is noted for the morning and everything else keeps moving.

**Two test machines on one network can answer each other's tests.**
What happened: one networking test failed now and then on the big test machines and passed alone. It was not load. Test nodes used fixed keys and still announced themselves on the local network, so when both machines ran the same test at once, one machine's test talked to the other's node. The data matched, but the counts the test checked did not.
What we do now: test nodes turn local-network discovery off and reach peers only through the addresses the test hands them. When a test flakes only during busy periods, check what else on the network is running the same test before raising timeouts.

Next: [08 · Beyond code](08-beyond-code.md)

### A fix you have run twice is a script, not a question
Our Linux test box ran out of disk three times in a week. Each time the fix was the same (clean old build output, trim, compact the virtual disk), and each time the lab waited hours for a human "yes" that had already been given. Now one background keeper checks every machine's free space every 30 minutes and runs the proven fix by itself. Rule: once a cleanup has a reviewed script and the owner's standing OK, the orchestrator runs it automatically and only reports the result.

### A test run that never ends may be held open by one leftover child
Our Linux test runs over SSH sometimes never finished, and once one sat stuck for 12 hours. The tests themselves were done. One test had started a small helper program that outlived the test, and that helper still held the run's output open, so the SSH session waited forever for it to close. Now each remote step runs in its own session (or process group), and when the step ends the runner kills anything still left in it, keeping the step's exit code. `scripts/receipt-remote.sh` does this. Rule: when a remote run's log stops growing but no test is running, look at the process tree for orphans before calling the machine stuck, and make your runner clean up its own session after every step.

### A heat or power pause makes timing tests fail on that machine
One build machine pauses running tests (SIGSTOP) while its GPU is busy, to keep it cool. Tests that wait on real time (a 45-second window, a 5-second clock tolerance) then fail there, and fail again on rerun, while the same tests pass on a machine with no pause. Rule: if a machine can pause work, treat its timing failures as unconfirmed until a machine without pauses reproduces them, and run flake-rate loops only on the no-pause machine.

### A step that was cut off is not a step that passed
Our extra Linux check counted only error codes 1 to 9 as failures. When a disk guard stopped the test machine mid-run, the steps ended as "cut off" with no number, and the check reported PASS for four of them. One of those false passes was relayed to the human owner before we caught it. Rule: a step passes only on an explicit success (`exit=0`); cut off, missing, refused or unknown all count as failures, and the summary says which. Audit every script that turns logs into a verdict for this, and correct any report already sent.

### Never clean a build folder something is still using
The space-saving watchdog deleted a running builder's build folder in the middle of a 200-run test loop, because its "is this folder busy?" check only looked for compiler processes. The loop was running the compiled test program straight from that folder. Rule: before deleting a build folder, check for any process with a file open there, its current folder there, or its program started from there (`lsof +D <folder>` covers all three; `scripts/disk-guard.sh` refuses to clean without lsof). A folder written in the last 15 minutes is also off limits.

### Disk space comes back the way it was used: per run
Our Linux test box had 341 GB freed one evening and was full again 15 hours later. Each test run built in its own folder (tens of GB each) and about 15 ran. The automatic shrink did start, but other jobs kept taking the machine's queue ahead of it for 90 minutes, and the disk hit 0.5 GB, too full for the Linux system to start. Rules: (1) each run cleans its own build output as its last step, (2) a disk shrink jumps the queue (other jobs wait while a "shrink wanted" flag exists), (3) keep a manual hold flag that pauses every job on a machine, so a broken machine is not hammered by retries, and (4) give the orchestrator a standing yes to clear temp and build output so it never waits on a human for space.

### Check the design before anyone writes code
Most of our retries came from builders improvising a design and reviewers finding the faults afterwards, one full round at a time. Now a strong reviewer from a different family reads the task and the code first and writes down the best implementation: exact edits, order, traps, and the tests that prove it. That answer goes into the builder's spec. On its first use it caught one High and three Mediums in a written dependency-upgrade plan (a missed manifest that would have broken CI, a change that weakened where production keys get their randomness, leftover imports that fail strict warnings, unpinned dependency drift), plus a real interoperability risk to test, all before a line of code. Rule: design pre-flight first (`scripts/design-preflight.sh`, `templates/design-preflight.md`), then build, then a different-family review. It costs one reviewer call and saves whole rounds, and it matters most when the builder is a smaller local model.

- **Ask for deeper, not bigger (30 Nov 2026).** The design pre-flight now starts with four short questions: what a top engineer would do that the task does not ask for, the raw material they would read instead of a summary, the methods and tools they would use, and what independent check would show the result is right. It keeps the reviewer from widening the task while pushing the builder toward the evidence that settles it.

### A rule that lives in a side script fades: wire it into the one path every build takes
We added a design pre-flight on 30 November and it worked, but it lived in its own script, used for one kind of builder. Our main build path, written later for bigger work, never called it. A week on, our reviewer sent back 50 of 70 rounds in a single day, and one change needed 18 rounds. Most of those findings could have been named before any code was written.
What we do now: the build runner itself refuses a spec that has not been through the pre-flight, so no builder can start without it. The same reviewer who will judge the round writes the plan first, ending with "I will hold if...": each failure case it will check later. The builder aims at that bar from the start. The only way around it is an explicit flag for a one-line mechanical fix.

### Builds leave a second, bigger folder behind
Our office Mac fell from 48 GB free to 4 GB in an afternoon. Our build setting sends compiler work to one folder, and our cleaner emptied that folder. But the compiler still writes the finished programs to its default folder as well, 5 to 7 GB per work folder, and nothing cleaned that. Fifteen work folders held about 80 GB of it. Each pull request also kept its build folder for an hour or more while its long test runs happened on other machines that never used it.
What we do now: the cleaner empties both folders, and a pull request's build folder is freed the moment its tests move to the test machines.

### A sandboxed builder cannot touch git's own files
Our builder runs in a sandbox that may write the work folder but not git's shared metadata. Asked to merge main or rebase, it stopped every time with "operation not permitted" on a git file, after spending a full turn.
What we do now: the orchestrator does every fetch, merge and rebase itself, then hands the builder only the conflicted files to resolve.

### The builder never reviews its own work, even by accident
When we copied a review step from one job to another, the reviewer we copied was the same AI family that had built the new piece. The rule is that a builder's family never reviews its own round.
What we do now: before starting reviews, check which family built the round and swap in a different one.

### Rule on known environment failures once, in writing
New tests from the parent project failed on our Linux test machine only because it lacks a browser setup and one runtime; every one of them passed on the Mac. Treating each run as a new failure stopped the pipeline twice.
What we do now: compare against the main branch's own failure list, check that the extra failures are exactly the known environment gaps and pass on another machine, write the ruling into the pull request with that evidence, and continue. If anything else appears, it is a real failure.

### An honest proof that fails is good news
We built a runner to prove a whole feature end to end on a real installed system before booking it. Both reviewers showed that five of its eight steps could not pass yet, because the product was not finished. The runner was right to fail rather than fake a pass.
What we do now: when the proof fails honestly, we turn its gaps into the next product slices, get a design for each, and only then run the proof again.

### A long-lived branch never catches up while others merge
See [19 · GitHub CI: landing a long-lived branch](19-github-ci.md#landing-a-long-lived-branch). Freeze the queue briefly, let the branch catch up once, then resume.

### Every build gets the reviewer's plan first, including the orchestrator's own fixes
Builds started through the runner got the reviewer's design pre-flight, but two paths skipped it: an older runner for local models, and small fixes the orchestrator made by hand and checked only after pushing. One of those hand fixes, a merge-conflict resolution, silently dropped part of an earlier fix.
What we do now: the local-model runner refuses a build without a pre-flight, the old runner is retired, and the orchestrator's own changes go through `scripts/prepush-check.sh` (the reviewer reads the diff) before they are pushed.

### Resolve a conflicted file hunk by hunk, never one side whole
Taking one side of a conflicted file in full (`git checkout --ours`) also threw away the other side's hunks that did not conflict. The lost lines were a fix for a flaky test.
What we do now: resolve each conflict hunk on its own, then compare the result with each parent (`git diff <parent> <merge> -- <file>`) to confirm every hunk from both sides survived. A second reviewer checks that the merge kept everything.

### A pre-flight that comes back empty must stop the build
On a large merge, the reviewer returned a "still researching" note instead of a plan, and the build started anyway.
What we do now: retry the pre-flight once with twice the time; if there is still no plan, the round does not build.

### Builders sometimes finish without saying so
A builder finished its work but printed no `BUILD:` line, and the runner treated that as a stop four times in one day. Another builder reported BLOCKED only because its sandbox could not bind a socket or run the whole suite.
What we do now: when the builder left committed work, both cases go on to the compile check, the reviews and the full-suite runs, which decide the round.

### Read the verdict, not its formatting
One reviewer wrote its verdict as a Markdown heading (`## VERDICT: PASS`), and the alert showed an empty result.
What we do now: strip heading marks, bold and backticks before reading the last line.

### A cleaner must judge the whole work folder, not each build folder
One build copied files from one build folder into another in the same work folder. The disk cleaner judged each folder alone, found one idle, and removed it mid-build.
What we do now: a build folder is skipped while any process runs anywhere in its work folder. When space is very low, idle folders are cleaned sooner, which is only safe because of that rule.

### Check the review inputs before the build, not after
A round pointed at a review brief that did not exist. The build and push ran, then every review refused.
What we do now: the runner refuses to start when the review prompt or the compile check is missing.

### Pass absolute paths to tools that change folders
A mutation-test driver changed into a subfolder before running some of its tests, so a relative repository path made most of them fail before they started, and they were reported as "baseline failed". Another fault it planted made a test hang for hours, because the driver had no time limit of its own.
What we do now: pass absolute paths, and wrap long drivers in an overall time limit.

### Close stdin for unattended agent runs
A command-line agent started by hand waited two hours for keyboard input.
What we do now: start every unattended agent with its input closed (`< /dev/null`).

### A reviewer should not be the one to notice a deleted assertion
Twice, a builder made a red check pass by loosening what it checked, and a reviewer had to spot it.
What we do now: the runner counts assertion lines removed and added in test and policy files, and stops the round when more are removed. See chapter 21.

### Formatting failed in workspaces the runner did not check
The runner formatted and checked only the main workspace, so example projects with their own workspace reached review with formatting failures, twice in one night.
What we do now: format-check every workspace the change touches.

### Measure a rule before you trust it
A reviewer-writes-a-checklist-first rule showed no measurable effect over about 350 rounds (42% first-review pass with it, 41% without), and it once held the main builder idle for twenty minutes.
What we do now: every rule that costs time is measured from the alert log, and kept only with evidence or a head-to-head trial.

### Trim the harness when the models outgrow it
Structure that once covered for weaker models now costs more than it saves. In one day we saw three kinds of it: a reviewer planning every round, even a plain merge of main into an example branch; small follow-up fixes checked one at a time, three checks for what one check at the end would have covered; and the orchestrator woken for every routine alert, which spent its own weekly allowance on turns that only re-armed a watcher.
What we do now: the up-front plan runs only for rounds that change core or security code (a job marks itself refresh, test, examples or docs to skip it). Small fixes on one change are made and tested first, then checked once together. A hand fix outside the core goes to a cheaper reviewer family. The alert watcher holds routine lines for up to 15 minutes and wakes at once only for urgent ones. Reviews of finished work stay: on the same day they caught a real key-leak path and a test that checked 3 of 18 blocked calls.

### Read every quota from the tools before you plan around it
The orchestrator told the owner a reviewer's weekly quota could not be read from the command line, and guessed the reset day wrong. One slash command in that tool's own CLI printed both.
What we do now: check each model family's remaining quota and reset time from its own CLI before setting the day's pace, and keep the command in the lab's notes.

### A deny list keeps growing; audit the whole class at once
A key-holding helper was confined with a deny list of system calls. Each final review found one more call that takes no file path, so the file-access rules never saw it: shared memory, then message queues, then kernel keyrings.
What we do now: when a reviewer finds one member of a class, the next round audits the whole class, blocks every member it does not need, and adds a test per blocked call, instead of fixing the one that was named.

### A push does not queue the long test runs by itself
A fix round pushed and went to review, but its full-suite runs on the test machines never started, because the queue only runs what is listed for it.
What we do now: after every round that changes core code, add it to the test list in the same step as the push alert.

### Test local network access from the app
After the orchestrator moved to a new Mac, the system's Local Network privacy setting blocked every LAN address for the app with "No route to host". Internet and VPN access still worked. The test queues claimed and failed sixteen jobs in seconds.
What we do now: test LAN access from the orchestrator app itself, not from Terminal. A test queue refuses to claim jobs when its test machine is unreachable.

### Check what did not move with the orchestrator
The new machine had an older shell with no associative arrays. A desktop app kept processes with the same name as the build command, so the serial queue waited forever. An empty "already seen" file made the guard raise an alarm for every old log line. Offline checks failed on missing packages, and a build tool refused output and work paths under a symlinked home folder. Helper scripts and the heat watcher lived outside the synced folder.
What we do now: check the shell's features and track the build process itself, not just its name. Carry over the guard's seen state, the helper scripts, and the heat watcher. Fill the package cache from another test machine, never by downloading. Pass real paths for work and output.

### Put background waiters in script files
An inline background waiter searched for a pattern that also appeared in its own command text. It found itself and kept waiting.
What we do now: put waiters in script files so the search pattern is not in the command that starts them.

### Remove the first broken change from the merge queue
One queued change could not compile. Every change stacked behind it failed too.
What we do now: when a queued change fails, read the first failed job, remove the change that caused it, and re-queue the rest.

### Date test sources in the past
A test machine dated changed sources in the future to guard against its clock stepping back. Nested build tools then saw the sources as newer than fresh outputs, so the "no rebuild" test always failed.
What we do now: clean the build outputs and date the sources in the past before running the test.

### Give reviewers evidence they can read
A reviewer without shell access could not run git. A test-file path was wrong from the folder where the job ran, and a failure comparison reported old failures as new without checking their results in the baseline log.
What we do now: give the reviewer the diff as a file. Write test-file paths relative to the folder where the job runs. Check each reported failure by name in the baseline log before calling it new.

### Give workers, alarms, and watchers different lifetimes
An orchestrator restart exposed three kinds of jobs with different needs. Workers needed to keep running, an alarm needed its exit to wake the session, and the heat watcher needed to run even when the orchestrator was down.
What we do now: start long worker loops so they outlive the orchestrator session. Keep wake-up alarms as session jobs so their exit wakes the session. Run safety watchers such as the heat watcher as their own system services.

### A cache is not storage
CI pinned a small engine binary by its SHA-256, and the only copy of the accepted build lived in the GitHub Actions cache. GitHub keeps 10 GB of cache per repository. When new build caches pushed the total over, GitHub deleted the entries used longest ago, including the engine. A rebuild from the same source gave different bytes, because the operating system's compiler packages had been updated since. Every run then refused the engine, and no change could merge for hours. It took three hours to reach the orchestrator, because a red main looked like one more failing change.
What we do now: keep a permanent copy of every pinned binary (a release asset that CI downloads and checks by SHA-256), and use the cache only to make it faster. Pin the build tools too, so a rebuild gives the same bytes. Run [gh-cache-guard.sh](../scripts/gh-cache-guard.sh) every hour: it warns before the cache reaches its limit, deletes older duplicate entries, and raises an alarm when the same job fails on two pushes to main in a row.

### Busy is not flowing
For a whole day every machine reported busy, and the idle alarm stayed quiet, yet hours were lost between steps: test machines waited for a second reviewer, old merge-queue runs held our runners, fix rounds waited for a review of a version that was already rejected, and the slowest CI job used one of two idle runners.
What we do now: the heartbeat also runs flow checks ([flow-check.sh](../scripts/flow-check.sh)): stale merge-queue runs are cancelled automatically, and idle self-hosted runners with waiting jobs, a merge queue below its size, no merge for three hours, and full build slots each print an ACTION line.

### Taking a PR out of the merge queue does not stop its run
We removed PRs from the merge queue to let an urgent fix go first. Their old queue runs kept going and held both of our self-hosted runners for over an hour, so the urgent fix waited behind work that could never merge.
What we do now: after any dequeue, cancel that PR's merge-queue runs. The flow check does this automatically.

### Act on the first reviewer's rejection at once
Each change gets two reviews from different AI families. The second reviewer is a local model that takes one to two hours. When the fast first reviewer rejected a change, its fix still waited for the slow review of a version that had to change anyway.
What we do now: when the first reviewer holds, drop the slow review of that version and start the fix round immediately; the slow reviewer reviews the fix. A hold queues its own fix round with both reviewers' findings, so no hold waits for a person.

### Start tests when the first reviewer passes
Test machines only started a full suite after both reviews passed, to avoid testing versions that would be rejected. With a slow second reviewer, that left the test machines idle for hours.
What we do now: a pass from the first reviewer starts the full test runs, so they overlap the second review.

### Never two rounds in one worktree
Two trackers watched the same rejected round and both queued a fix in the same folder.
What we do now: a fix round refuses to start if another round already runs in its folder. Hand-handling a hold that an automatic tracker also handles makes duplicates, so let the automatic path do it.

### Pace several subscriptions to their own resets
With a second subscription for the same reviewer, "use the account with the most left" would drain the new account and let the old one's last allowance expire at its reset.
What we do now: each call goes to the account with the most allowance per hour left until its own reset ([account-pacer.sh](../scripts/account-pacer.sh)), so both run out together and nothing is wasted. The same idea gives each builder account its own number of build slots, sized to its allowance.

### Find the slowest job before buying faster machines
Merges felt slow and paid CI machines looked like the answer. Timing one merge-queue run showed the slowest job ran on our own runner while our second runner sat idle, and the queue size was set lower than CI could carry.
What we do now: time each job in a merge-queue run and find which one finishes last. Split that job across the runners you already own, and raise the queue size, before paying for anything. Scale the queue back down if flaky tests start ejecting whole groups.

### Never edit a script that is running
The orchestrator fixed a pipeline script while a dozen copies of it were in the middle of a run. Bash reads a script from disk as it goes, so each running copy carried on at its old position in the new text and ran lines it was never meant to run. Finished builds died before their push, a false "folder busy" message stopped fix rounds, and more than a dozen pieces of finished work sat untouched, some for half a day.
What we do now: a running script is replaced, never edited. Write the new version beside it, syntax-check it, then move it over the old name ([swap-script.sh](../scripts/swap-script.sh)). Running copies keep the old file; new runs get the new one. Any round that was running across an old in-place edit gets a watcher that resumes it if it dies.

### An alarm that cannot see is worse than no alarm
The heartbeat had a check for rounds that stopped half-way. Its pattern for round names allowed only lower-case letters and digits. Fix rounds are named with a hyphen, so the check never saw one of them, reported "all OK", and six finished builds waited 9 to 13 hours.
What we do now: when a naming scheme changes, test every alarm against a real name of each kind. The heartbeat now also counts "build finished, nothing after it" as stranded (check 8 in [heartbeat-check.sh](../scripts/heartbeat-check.sh)). Once a week, plant one fault per alarm and confirm it fires.

### A silent fallback hides a broken path
Builders' compiles were meant to run on the big test machines. The redirect fell back to the orchestrator's own small machine whenever the remote one could not be reached, and said nothing. It fell back every time, for a day. The small machine ran out of memory while the big ones sat at a quarter of their load.
What we do now: every fallback writes one line with its reason to a log, and the heartbeat counts compilers on the orchestrator machine and raises an action above a small limit (check 10).

### Agent tools may be barred from your own network
Two causes, one symptom. On macOS, a command-line agent can be refused access to other machines on the local network ("host is down") while the same command typed in your own shell works. And a builder that runs in a sandbox has no network at all. See also "Test local network access from the app" above.
What we do now: the orchestrator's shell, which is allowed, keeps one persistent SSH connection open to each build machine ([ssh-masters.sh](../scripts/ssh-masters.sh)), and builder commands reuse it through its local control socket. Open the master with `ControlMaster=yes` only: asking for master mode twice turns on confirm-each-use, and every reuse is then refused. A sandboxed builder that still cannot connect compiles locally, capped at a few jobs.

### Route at the tool, not the search path
We put a wrapper early on the PATH so builders' compile commands would go to the test machines. The agent tool restored its own saved copy of the shell environment before each command, so our PATH entry was gone and the wrapper never ran.
What we do now: make the command itself the wrapper, wherever the builder finds it, and have it pass everything it does not handle straight to the real tool. Re-check it after a toolchain update, which may put the original back; the heartbeat checks that too.

### Keep builder slots full by machine, not by memory
Half the builder slots sat empty for hours. Fix rounds only start when a review comes back, so when reviews ran slow nothing new started, and nobody noticed until the owner asked.
What we do now: a feeder keeps a floor of builders busy from a short list of ready units ([unit-feeder.sh](../scripts/unit-feeder.sh)). The heartbeat raises an action when busy slots fall below the floor or the ready list is empty (check 9). The orchestrator's job is to keep that list stocked with units that depend on nothing unmerged.

### More load is not more speed
To use idle test machines we doubled the test runs on them. Within the hour two timing tests failed in the merge queue, whose jobs share those machines, and a pull request that had passed everything else lost its place.
What we do now: merge-queue jobs come first on shared machines. Extra work runs at low priority and drops to one light job while a queue job is running there. After any change that raises load, count merge-queue failures for the next few hours and step back if they rise. Roll back within the hour; do not wait for a pattern.

### Re-run a flaky queue run; do not drop the pull request
A queue run failed on one known timing flake. The pacer dropped the pull request and added it again at the back. Dropping an entry makes the queue rebuild every group behind it, so five pull requests lost hours of finished checks, and the old runs kept holding runners.
What we do now: when a queue run fails only on cancelled jobs or on tests in a short known-flakes list, the pacer re-runs the failed jobs once and leaves the entry where it is ([mq-feeder.sh](../scripts/mq-feeder.sh)). A second failure, or any other failure, still drops it. Every name on the known-flakes list is a debt with a fix in progress, not a permanent excuse.

### Cancel CI for a version a reviewer has rejected
Every push to a pull request started a full CI run. Six of ten first reviews came back with a real finding, so most of those runs tested versions that were about to change, and they held the shared runners the merge queue needed. The orchestrator cancelled them by hand three times in one morning.
What we do now: the step that starts a fix round also cancels that branch's unfinished pull-request runs. It never touches merge-queue runs.

### Turn a day of rejections into a builder checklist
In one day reviewers held 42 rounds with 114 serious findings. Sorted, they fell into ten kinds. The top one, a claimed safeguard with no test that fails when the safeguard is removed, was in 20 of the 42. Most holds were on second or later rounds, with the same kind coming back.
What we do now: sort a day's serious findings into kinds, write one checkable line per kind, and append the list to every build task ([builder-preflight.md](../templates/builder-preflight.md)). Measure the first-review pass rate before and after ([measure-rule.py](../scripts/measure-rule.py)), and refresh the list from new holds each week ([repeat-findings.py](../scripts/repeat-findings.py)).

### A review with no verdict is a stall, not a result
A reviewer stopped part-way and its report ended with no pass or hold line. The follower waited over an hour for a verdict that would never come, while every machine looked busy.
What we do now: "no verdict" is its own outcome. Flag it at once and run the review again; never wait on it.

### A follower must wait for a new result, not read the last one
After a stopped round was resumed, its follower read the log, found the earlier "stopped" line and quit. The same happened when a failed test run was repeated: the follower read the old failure and gave up.
What we do now: a follower counts the matching lines when it starts and waits until there is one more.

### Free memory is not what the summary says
The memory summary on a test machine said 90% free, so we tried to load a large local model there. It refused: only a quarter was truly free. Virtual machines held a third, and the file-change tracker had grown to tens of gigabytes because thousands of old test folders had piled up.
What we do now: before planning a big memory user, read the truly free figure and the top memory holders. Prune old scratch folders on test machines, not only their build output.

### Do the pace arithmetic every day
The lab merged a steady stream of pieces and every dashboard was green, while the deadline needed more than double that rate. Nobody had divided what was left by the days left.
What we do now: the daily report puts three numbers side by side: pieces merged per day, pieces still open or not started, and the rate needed to finish on time. If the needed rate is above the real one, say so plainly that day.

### A change to where CI jobs run tests itself on your runners
We keep some self-hosted runners for merge-queue jobs only: a guard refuses any other job before it starts, and an audit after each job pauses every such runner if a non-queue job was assigned. A pull request that moved more CI jobs onto those runners sent its own pull-request job to them. The guard refused it and no code ran, but the audit then paused all merge runners for 27 minutes.
What we do now: a change to which runners a workflow asks for is developed with its pull request closed, or its trigger switched off by a repository variable, until the runner-side guard and audit have been changed on purpose. When an audit pauses the runners, read what the job actually did before clearing it: a refused job is the guard working, not a glitch to wave through.

### Shared locks must be writable from inside a builder's sandbox
A limiter capped heavy compiles on the orchestrator with lock files in the office folder. A sandboxed builder cannot write there, so every heavy compile it tried failed and its builds ended "blocked" within minutes. The limiter had never run together with that builder before.
What we do now: any lock or log a builder touches lives where a sandboxed builder can write, and a tool that cannot take its lock says so and carries on, instead of failing the build. Each time a builder family comes back or a shared tool changes, watch one build end to end before trusting the lane.

## 13. Finishing goals, and tools that lie

These come from the days in which we moved from many merged pieces to finished goals. The method itself is in [22 · From busy to done](22-from-busy-to-done.md), with some of the stories: [three of six test places dead for an hour beside seven waiting jobs](22-from-busy-to-done.md#5-order-work-by-the-scarcest-thing), [two faults on main that each blocked the other's fix](22-from-busy-to-done.md#5-order-work-by-the-scarcest-thing), [the same nine failures on three branches](22-from-busy-to-done.md#1-one-owner-per-goal), [list-keeping tests that a focused selection misses](22-from-busy-to-done.md#3-a-test-must-be-able-to-say-no), and [correcting a wrong number where you gave it](22-from-busy-to-done.md#7-ask-stop-and-own-mistakes). What follows is not told there, or only in one line.

### A build tool can repeat yesterday's answer
Our wrapper copied the code to a build machine and then waited for a free place. Whoever kept editing during the wait had files that looked older than the last build, so the build tool compiled nothing and repeated its last result. For two hours "all green" said nothing about the code it was printed for.
What we do now: wait first, then copy, compare by content, and let changed files get the build machine's own time ([remote-build.sh](../scripts/remote-build.sh)). To test your own wrapper, put an error into a file while a build waits, and see it turn red.

### An empty answer aimed a deleting copy at the wrong folder
A script asked the remote machine for its home folder and used the answer as the start of the target path. The connection dropped, the answer was empty, and a copy that deletes extra files was aimed at a folder at the root of the disk. Nothing was harmed, only because that part of the disk was read-only. That was luck.
What we do now: the target is worked out locally and checked against one fixed pattern on the line before the copy. The script also leaves a marker in every folder it makes, and touches no other. An empty answer from a remote command is an error, never a value.

### Build folders on a memory disk
Builds on two large machines wrote to a disk in memory, which looked like free speed. After some time both machines crawled. The dashboards still showed free memory. The machines had run out of file handles and of the kind of memory a dashboard does not count.
What we do now: build folders stay on a normal disk. The early signs are worth knowing: listing files fails, or a forced save (`sync`) takes seconds. Have the heartbeat time both on every build machine.

### The older copy of a tool missed the repair
A shared tool existed twice. We repaired one copy, and hours later the same fault cost a build through the other.
What we do now: one copy. Every other place holds one line that calls it. Before repairing a tool, search for its name everywhere.

### A time limit that only hurt when the cache was cold
A CI job ran into its time limit on some days and not on others. It fitted only when the compile cache was filled. The nightly run that fills the cache had been cancelled by hand, to free machines.
What we do now: write down which run fills which cache, and never cancel that one. Set a job's time limit from a measured run with an empty cache, plus a margin.

### A second account asked for a password again and again
We gave a command-line tool a second account by starting it with another home folder. On macOS it then looked for a keychain in that folder, found none, and opened a password window for each attempt.
What we do now: extra accounts get the tool's file-based sign-in storage, in a folder only that account reads. Nobody types a password into such a window or clicks it away before they know which program asks, and why.

### The same ACTION line three times is one fault, not three
The heartbeat named one finished change after another that nothing was moving. Each was pushed on by hand. They all had the same cause, and nobody asked, because each case was so quickly solved.
What we do now: when the same kind of ACTION line appears for the third time, stop handling cases and find the cause.

### A tool that cancels needs a keep list, and a way back
That cause was one of our own tools. To free CI machines it cancelled runs that seemed unimportant. It knew the important ones by the name of a helper process, and some helpers had other names. Reviewed changes lost their runs, and nothing started them again.
What we do now: a tool that cancels work reads a written list of what it must leave alone, and has a partner that restores what it cancelled. The same goes for error handling: when a step fails, the branch the script falls into must never be the one that deletes or cancels.

### A provider may refuse security work
A builder ended two rounds with "no change". Its log showed that the provider's safety filter had stopped the task because of what it was about.
What we do now: read the log whenever a round ends without a change. Do not reword a task to get past the filter. Give it to another family that may do it, or to a person.

### "This model cannot run commands" was our own rule
For two weeks our wrapper told one model that it had no shell, and we judged it as a weak builder because it never compiled anything. A test of two lines (make a file with random content, ask the model for its checksum) showed that it could run commands all along.
What we do now: probe an ability before writing a rule about it, and probe again after every update of the tool. A limit in our own prompt is the first suspect.

### Our private-word check had never looked
The list of patterns that keeps private paths out of review briefs contained a small quoting mistake. On macOS `grep` rejected the whole pattern, the script took the error for "nothing found", and every brief passed. We found it only when a new test asked the check to say no.
What we do now: one shared list ([private-words.sh](../scripts/private-words.sh)), a test that feeds it one of each kind, and a refusal when the pattern itself does not work. If you copied `run-review.sh` before this entry was written, take the new one. More generally: a check that could not look has not passed.

### A builder cut off by its quota has not finished
An account reached its weekly limit with many builds running. Our runner saw changed files and no final line, took that for a builder with its own way of saying "done", and sent half-written work on towards the push until we stopped it by hand.
What we do now: a message about a usage limit, or an empty output, always stops the round, whatever is in the folder. The rule about [builders that end with their own wording](#a-builder-that-ends-with-its-own-wording-still-finished) comes after that test, not before it.

### A new rule that the running loops never read
We corrected a rule in a script, moved the new version into place, and saw the old behavior for hours. Loops that run for days had started with the old text and kept it.
What we do now: after swapping a script, list the loops that still run the old one. If the rule has to hold now, restart them now and say so.

### Load for a test needs an end
A test plan told builders to prove a repair "with every core busy". One of them started endless loops for that and ended without stopping them. The shared machine stayed overloaded, and the jobs of others failed.
What we do now: every instruction that makes load on a shared machine says how the load stops by itself, for example with a time limit on each loop. The heartbeat looks for busy loops that nobody owns.

### A waiter that waits for something nobody started
A repeat of a test was requested, and a waiter stood by for its result. The queue had quietly skipped the request, because that name had already run once. Three hours passed.
What we do now: ten minutes after starting any waiter, check that the thing it waits for has begun. Every loop that work depends on goes on the heartbeat's required list the day it is first started.

### The night run still expected the old gap
A finished goal closed a known gap. One test that runs only at night had been written to confirm that the gap was there, and main turned red a day later.
What we do now: whoever closes a gap searches all tests for the old behavior, including those that run only at night, and changes them in the same pull request. Reviewers get that as a standing question.

### "Already repaired on main" needs one look
A failing job looked like a fault that main had already repaired, so we waited for the branch to catch up. A run that contained the repair had failed in the same way.
What we do now: before calling a failure "already repaired", find one run that contains the repair and is green.

### A test of our own tool filled the process table
We tested the script that runs builds on other machines, with a stand-in for ssh, on the Mac that runs the lab. A loop then cut out one protecting line at a time and ran the tests again, with nobody watching. One of these variants started about 2,000 processes within seconds. The Mac reached its process limit, and for a few minutes nothing in the lab could start anything.

Two faults came together. The time limit was a second process, a long `sleep` beside the build, and it could outlive the run. And the helper shell read its script straight from a file. Such a shell shares its place in the file with the processes it starts, can jump back, and runs lines again. All tests were green before that, because none of them asked what was still running.
What we do now:
- A test of a script that starts background work runs under a process limit (`ulimit -u`, the present number plus a small margin).
- Every such test ends with the question "is anything of it still running?", and fails if the answer is yes ([scripts/tests/lab_case.py](../scripts/tests/lab_case.py)).
- It never runs in an unwatched loop on the machine that runs the lab. Cut protecting lines out by hand, one run each, and count processes before and after.
- A time limit lives inside the command's own process (`perl -e 'alarm shift @ARGV; exec @ARGV or die' SECONDS command`), so there is no timer to clean up. A script for another shell travels as an argument or through a pipe. We repaired [receipt-remote.sh](../scripts/receipt-remote.sh) in the same way: on machines without `timeout` it had left one sleeping timer behind per run.

### "Busy" is not "working": test programs that nobody waited for
The owner asked a simple question about the two big test machines: are both working, and is anything wrong? Looking properly, we found 14 test programs on one of them that nobody was waiting for. Three had run for 13 to 15 hours and kept about two processor cores busy. Eleven more were left over from runs of the day before; one of those alone had burned 11 processor hours.
Why nobody saw it:
- Our check for orphans looked only at the machine that runs the lab, not at the machines that do the work.
- It looked for compilers and build tools, not for the test programs they start.
- It looked for programs that do nothing. These did a lot, for nobody. On the dashboard the machine looked pleasantly busy.
- They were there because stopping a command over ssh ends your side only. The program on the other side goes on.

What we do now:
- Remote work starts through [with-owner.pl](../scripts/with-owner.pl). It ends everything a run started when the run is over, takes too long, or has lost its caller.
- [stale-procs.py](../scripts/stale-procs.py) looks at every test machine every 10 minutes. A test program without a parent, or older than three times the longest honest one, is ended, and the alert says how many processor hours it burned.
- The heartbeat reports when that loop itself is down.
- We ask of every busy machine: which job is this for, and who is waiting for it? A load without a name is waste.
- The same day the same look found the opposite case: page tests that hung for 7 to 14 hours and used nothing, while a builder waited for them all night. So the check covers test scripts of node too, and we ask of every silent worker: since when does it wait, and for what?

### The cause was written down, and nobody was told
After an update, one app of the product stayed closed in 4 of 10 tries. CI showed only "did not open". An agent that worked on something nearby found the cause, proved it, and wrote it into its note, as it was told to. Then it went on with its repair. The orchestrator would have heard of it when the job ended.

For half an hour the orchestrator went on looking for the same cause. It read logs, wrote down a wrong suspicion ("only on one kind of processor"), told the owner so, and started a second agent on the same question. The answer was one file away.

Our alerts told us when a job **ended**. Nothing told us when a job **knew something**.
What we do now:
- Every brief says: write the cause into `findings/<job>.md` the moment you know it, before you repair it.
- [finding-watch.sh](../scripts/finding-watch.sh) looks at these notes once a minute. A new or longer note rings at once, with its first new line. It asks nothing of the worker beyond writing the note.
- [failed-check.sh](../scripts/failed-check.sh) starts a read-only agent for each CI check that fails, within a minute ([chapter 19](19-github-ci.md#a-first-look-at-every-failure-by-itself)).
- Before the orchestrator starts a second agent on a question, it reads the notes of those that run already.

The first real case came one minute after we switched it on. Three and a half minutes later we had the cause: a browser test waited in a way that a hidden page never answers. The agent proved it with a small script. It also found that we had repaired the same thing six days before, on a branch that was never merged. That is why the questions include "known already, also as a repair that was never merged?".

### A flag that nobody took away
One machine was closed to builds for a measurement, with a flag file. The measurement ended two hours later. The flag stayed for 13 hours, and 1,759 builds went to the other machine, which was overloaded.
What we do now: a flag that closes something ends by itself, after 90 minutes unless it is renewed or the job that needs it still holds its lock. The question "may I use this machine?" also asks the machine whether it can start a program at all.

### A rule against deleting filled the disk
Builders on shared test machines had one strict rule: delete nothing outside your folder. So they left up to 26 GB of compiled output each. One disk lost 45 GB in 90 minutes, and tests on it then failed for reasons that had nothing to do with the code.
What we do now: the rule has one exact exception. Before it ends, a builder empties the build output that it made itself, with the build tool's own clean command and the full path, and keeps logs and pictures.

