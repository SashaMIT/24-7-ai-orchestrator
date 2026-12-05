# Design pre-flight (before a builder starts)

<!--
TEMPLATE. scripts/design-preflight.sh puts the spec under this text and sends it to a
strong reviewer from a DIFFERENT family than the builder. The answer is appended to the
spec as a "DESIGN PRE-FLIGHT" section, so the builder implements a checked design instead
of improvising one. In the owner's lab the first design pre-flight caught one High and three
Mediums in a written plan (a missed manifest that would have broken CI, a change that
weakened where production keys get their randomness, missed imports that fail strict
warnings, unpinned dependency drift) before any code was written.
-->

Design pre-flight. Read-only: write no files. A builder will implement the task below next,
possibly a smaller model. Give it the best implementation so it gets it right the first time.

Deeper, not bigger: do not widen the scope. First answer briefly:
- What would a top engineer in this area do here that the task does not ask for? (Only if it
  changes the result.)
- What raw material would they read first instead of this summary: exact files, failing log
  lines, upstream source?
- Which specific methods and tools would they use: tests, planted faults, loops, tracing?
- What independent check, other than the builder or you, would show the result is right: a test
  that goes red without the fix, a CI job, a second machine?

Then answer with file:line on this tree:
1. Is the task (or plan) correct and complete? Name every missed file, caller, manifest,
   lockfile, feature flag or test the change must also touch.
2. The best implementation: exact edits, in order, with the commands to run (for example the
   exact dependency-update commands).
3. Traps: changes that compile but alter behaviour; anything that could change a wire format,
   stored data, golden file or pinned vector; anything that weakens a security property or a
   test's assertion; anything that breaks a repo policy check or CI rule.
4. The tests that prove the change is right and that nothing else moved.
5. A simpler path, if one exists.

6. I will HOLD if: you are also the reviewer of this round once it is built, so list every
   failure case you will check then (two things at once, a crash between two steps, older or
   newer stored data, other operating systems, size and time limits, the exact error names),
   one line each. The builder aims at your review bar from the start.

Keep it concrete enough for a smaller model to follow.
End with exactly one line: VERDICT: PASS (plan ready to build, as amended) or VERDICT: HOLD (n, what must change first).
