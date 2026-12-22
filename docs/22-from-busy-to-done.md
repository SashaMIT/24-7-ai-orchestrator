# 22 · From busy to done

For weeks our lab merged many good pieces a day, every machine was busy, and not one goal was finished. Then we changed how the work is owned, how it is proven and how reviews end. Within a day, goals that had stood still for weeks passed on the real product, each still on its own branch. Bringing them to main one by one is the next stretch, and until then our own table says none is closed. This chapter is what changed, as rules you can copy.

The short version:

1. **One owner per goal**, from the first line to the proof on the real product.
2. **A goal counts only when the installed product does it**, on every system, at one commit, on the main branch.
3. **A test must be able to say no.** What it did not see is a failure, not a pass.
4. **Reviews have an end.** From the third look on, a written rule says what must be fixed and what goes on a list.
5. **When the same kind of fault returns, stop patching** and find the one rule that makes the whole kind impossible.
6. **The scarcest machine sets the order of work**, and the change that unblocks everybody goes first.

---

## 1. One owner per goal

We had cut every goal into small pieces for many builders. Each piece passed its own tests and its reviews. Nobody was responsible for the pieces working together, and most of them were never connected to anything a person could reach.

**What we do now**

- Each goal has one owner: a long-running agent that keeps its context, joins the existing pieces into one combined change, closes the gaps between them, and proves the result.
- The owner gets the finish line in plain words ("Done means"), not a list of tasks. How to get there is theirs.
- The owner says what is proven, by which run, at which commit, and what is not. "Not run" is a normal line in a report.
- No new pieces while old ones are unconnected. Ask of every open change: *which goal does this close, and what is still missing after it?*

Small pieces are still right for the parts of a change (see [04](04-pipeline.md)). What changed is that somebody owns the whole.

**Before an owner builds, ask for a list:** works on the real product, half connected, missing, each with a size. That list is usually the most valuable hour of the whole goal. Ours found features that had passed every test and could not be used by anyone.

The brief we give every owner is in [templates/owner-brief.md](../templates/owner-brief.md).

### The orchestrator's part

With twenty owners the orchestrator writes almost no code. It decides and connects:

- **Pass every finding to its owner the moment it arrives**, with a ruling: must be fixed here, or goes on the list. A review nobody has read costs an hour an hour.
- **Tell owners what others found.** The same nine test failures appeared on three branches. They came from one shared piece, so one owner fixed them once.
- **Decide the landing order early, and who adapts.** Whoever lands second does the merge. Ask an owner who is waiting to read the neighbours' branches: one of ours found a fault that existed on *no* branch yet and would have broken every app the day two of them met.
- **Bundle changes that force everybody to rebuild.** If three goals change the same public interface, give the file to one owner, who collects all planned changes into one version.

---

## 2. Count only what the real product does

A feature can pass thousands of tests and still not be reachable. Keep one table for the whole project, made by a script ([goals-table.py](../scripts/goals-table.py)), with one row per goal and only four possible answers:

| Answer | Meaning |
|---|---|
| **PASS** | The installed product did the thing, in front of the test |
| **FAIL** | It was tried and did not work |
| **NOT CONNECTED** | The parts exist, but no person can reach them |
| **NO RESULT** | The test could not run here; says nothing |

`NOT CONNECTED` is the row that changed how we work. It turned "95% done" into an honest list of what nobody had wired up.

**Rules for the table**

- Test the program people install, started the way people start it, in a clean home. Not a test build, not a function call.
- A goal closes only when **the same commit** passes on every system you support **and** that commit is on the main branch.
- Use the test file that is in the proven commit and that main still has today. An old, easier test must not close a goal.
- Take the program from the build tool's own output. If a second build folder exists, sooner or later you will test yesterday's program under today's commit.
- When the test runner changes, older results stop counting. So **freeze the runner** as early as you can, and tell every owner the time from which results count.
- Run the table on main after every merge, by itself. The most important message it can send is "this goal was closed and is not any more".

**Tell the truth downwards too.** When we made the tests stricter, our own score fell from two goals to one and then to none. We reported each correction the same hour. A score that can only rise is not a score.

---

## 3. A test must be able to say no

Most false passes we found were not lies. The test had simply not looked.

- **Three answers for every fact: seen and right, seen and wrong, not seen.** Only the first counts. "Not seen" is tried again and ends as a failure with its reason. Print the numbers at the end: *215 of 215 facts seen*.
- **Let the person say no first.** A test of a permission must see a refusal before it sees an approval. Ours would have accepted a command that never asked.
- **Check the thing, not a sign of it.** A process that "runs" may still be loading. A page that contains the right word may be an error message. A file that contains the right address is not a button.
- **Every guard gets removed once.** Take out the line that protects, run the test, see it fail, put the line back. Do it one guard at a time.
- **Make the bad moment happen; do not wait for luck.** For a race, hold one side at the exact point. A test that loops and hopes passed for us on code that failed 20 times out of 20 in real use.
- **A skipped case is never a pass.** Say `INCOMPLETE` and fail, or name the one accepted gap and the change that removes it.
- **Run the lists, not only your own tests.** Tests that guard an inventory (every program we start, every network call, every key use) are easily missed by a focused selection. Name them in the brief.
- **Look at the screen.** Take pictures at desktop and phone size and look at them. Owners who did found faults that hundreds of passing tests had missed: a button that did nothing, a notice pushed off a phone screen.

---

## 4. Reviews that end

Two reviewers from other AI families read every combined change. They are very good, and they never run out of things to say. Without an end rule, a change goes round for days.

**Start early.** Review the owner's branch while its tests still run, before a pull request exists. It costs no CI time, and the findings arrive when they are cheapest.

**Brief the reviewer with your decisions.** Say what the change is for, what is decided and not up for discussion, what earlier findings were, and the two or three questions that matter most. A reviewer who does not know a decision will raise it every round. Never brief a verdict.

**From the third look on, this rule applies:**

| Finding | What happens |
|---|---|
| Anything high; anything touching keys, sign-in, permissions, other people's data or data loss; a false claim in the text; a check that would fail in CI | Fixed in this change |
| Medium, outside that list | Fixed if small and in your own lines; otherwise named under "Limits" and put on the follow-up list |
| Low | Fixed if it takes minutes; otherwise listed |

Nothing is hidden: every finding gets an answer, *fixed*, *listed*, or *wrong, and here is the line*. Both reviewers must still pass the change; a medium finding that you put on the list by a written ruling carries the label `[listed]` in their reports, so that it does not block ([review-prompt.md](../templates/review-prompt.md)). The last look covers only what changed since the look before.

**When the same kind returns, change the design.** This is the most useful sentence in this chapter. Examples from one morning:

- Five findings about a checker that counted what it had not seen became one rule: three answers per fact.
- Four rounds about old content flashing on screen became one rule: every opening has a number, and only the current number is painted.
- Three findings about a tool deleting the wrong folder became one rule: it deletes only what it can prove it made.
- A list of forbidden routes that always missed one became a closed list of allowed ones.

**A reviewer can be wrong, and an owner may say so**, with the line that proves it. And an owner who finds a fault in their own work and reports it is doing the job best of all. Thank them, plainly and every time. The next one will speak up sooner.

---

## 5. Order work by the scarcest thing

At any moment one thing limits the whole lab. For us it moved within a single day from CI machines, to Linux test places, to one stuck change. Ask every hour what it is.

**The change that unblocks everybody goes first.** Give it the machines, and hold back the rest. New versions of other changes can be published for review with their CI run cancelled, to run later.

**Two fixes can keep each other out.** Our main branch had two known faults. The fix for each was stopped by the other one, again and again. If a blocked change keeps failing on a fault that another reviewed change repairs, join the two.

**Do not test what is about to change.** Cancel a run when its version has been rejected, will be replaced, or must fail on a fault that is already known.

**Idle machines beside a waiting line mean something is broken.** We had seven tests waiting for a machine that was almost idle. Finished jobs had left a file behind in their lock, so half of the places were dead for an hour. Compare *who waits* with *how busy the machine is*; the difference is a fault, not a capacity problem. [scripts/place-lock.sh](../scripts/place-lock.sh) gives a machine several places and clears dead ones by itself.

**Recurring failures get an owner.** A test that fails in 7% of runs costs a large lab hours every day. Measure the rate on several versions, so nobody blames the wrong change, and give it to a builder with this brief: find the cause, no longer waiting time, no retry, and prove it with 200 runs.

---

## 6. Building on remote machines without fooling yourself

[scripts/remote-build.sh](../scripts/remote-build.sh) follows the first three rules here.

- **Wait first, then copy.** Our build wrapper copied the code, then waited for a free machine. An edit during the wait looked older than the build, and the build tool reported yesterday's result as a pass. Two hours of green results had to be thrown away. Copy right before you build, compare by content, and let changed files get the build machine's own time.
- **When a tool has lied, say from when to when**, and have everybody repeat what falls in between.
- **Never ask the remote machine where to copy to.** A dropped connection gives an empty answer, and a copy command that deletes extra files then aims at the wrong folder. Work the target out locally, and check it against a fixed pattern right before the copy.
- **One copy of every shared tool.** The second copy will miss the next repair. Make it one line that calls the first.
- **Memory disks are tempting and dangerous.** Two big test machines slowed to a crawl because build folders on a memory disk had used up memory and file handles that no dashboard showed. Watch free file handles as well as memory.
- **After a cleaner or lock is changed, look at the leftovers of the old version.** They do not disappear by themselves.

---

## 7. Ask, stop, and own mistakes

- **Making a check easier is the owner's decision, not yours.** A longer time limit so that a test passes, a softer rule, a skipped case: ask the human, with one sentence on what it changes. Ask *before* you publish.
- **When a permission check refuses you, stop.** Read why. Do not look for another way to the same end. In our case the refusal was right.
- **If a guard objects to your change, do not trick the guard.** One of our owners could have satisfied a safety test with a line that never runs, and told us instead. We gave up some speed and kept the guard.
- **A privacy or safety question that a plan answered carelessly may be answered again.** Decide for the person who uses the product, write down that you changed it, and tell the human.
- **Do not make the human chase you.** Correct a wrong number the moment you find it, in the same place you gave it.
- **One question at a time**, with what you recommend and what happens if they say no.

---

## 8. A morning with this method

| Before | After |
|---|---|
| Many pieces merged, no goal finished | Every goal has a name behind it and one line saying what is missing |
| "All tests pass" | "The installed product does it on both systems, at this commit" |
| Reviews repeat for days | Third look, written rule, last look at the difference only |
| Faults found by users or by luck | Faults found by reading a neighbour's branch |
| A dashboard full of green | A table with honest empty rows, and a shorter list every hour |

Start with one goal. Give it one owner, write "Done means" in words a customer would use, and let a script ask the real product. The first honest `NOT CONNECTED` will show you what to do next.

Next: back to the [README](../README.md).
