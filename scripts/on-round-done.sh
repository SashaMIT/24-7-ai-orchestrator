#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the check command, reviewers and test hosts before use.
# on-round-done.sh: when a build round ends with committed work,
#   1. compile-check the committed head (builders sometimes report green
#      on code that does not compile),
#   2. write one review brief: strict prompt + spec + log + diff,
#   3. start two reviews from two families other than the builder's,
#   4. start a full-suite receipt on every test host at the same commit
#      (RECEIPTS=now, the default), or leave receipts for the orchestrator
#      to start after both reviews pass (RECEIPTS=later, when test hosts
#      are scarce).
#
#   on-round-done.sh <builder-family> <job> <worktree> [spec]
#   DELTA_FROM=<last passed commit> on-round-done.sh ...   # review only the new delta
#
# Needs templates/ copied into $OFFICE/templates (docs/03, step 4).
# Reviews and receipts run detached on purpose: each writes its own ended
# line, and alert-watch.sh wakes the orchestrator. (Alarms are different:
# they must be started with the background-task feature.)
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
CHECK_CMD="${CHECK_CMD:-}"   # for example 'cargo check --locked --all-targets' or 'npm run build'
# Reviewer slots in order of preference, cloud or local; the first two families that are
# not the builder's are picked. Add more families as fallbacks.
REVIEWERS="${REVIEWERS:-gemini:gemini-fast deepseek:local-SPARKS}"
TEST_HOSTS="${TEST_HOSTS:-STUDIO_1_HOST LINUX_HOST}"
RECEIPTS="${RECEIPTS:-now}"
BASE="${BASE:-origin/main}"
PROMPT="${PROMPT:-$OFFICE/templates/review-prompt.md}"

bfam="${1:?builder family}"; job="${2:?job}"; wt="${3:?worktree}"; spec="${4:-$OFFICE/specs/$job.md}"
ended() { echo "$(date '+%Y-%m-%d %H:%M') ended: ROUND $job $*" >> "$ALERTS"; }
mkdir -p "$OFFICE/briefs" "$OFFICE/logs"
# Fail loudly: a brief without the prompt or the spec would be refused or meaningless.
[ -n "$CHECK_CMD" ] || { ended "STOPPED (CHECK_CMD not set)"; exit 1; }
[ -s "$PROMPT" ] || { ended "STOPPED (review prompt missing at $PROMPT: copy templates/ into $OFFICE/templates)"; exit 1; }
[ -s "$spec" ] || { ended "STOPPED (spec missing at $spec)"; exit 1; }

# 1. Clean, committed, compiling head.
[ -z "$(git -C "$wt" status --porcelain)" ] || { ended "STOPPED (uncommitted changes; commit first)"; exit 1; }
head=$(git -C "$wt" rev-parse HEAD)
if ! (cd "$wt" && bash -c "$CHECK_CMD") > "$OFFICE/logs/check-$job.log" 2>&1; then
  ended "STOPPED (does not compile at ${head:0:9}; see logs/check-$job.log)"; exit 1
fi

# 2. The brief, written to a temp file first so it can never truncate its own input.
#    Home paths become "~" (perl's \Q...\E quotes any special characters in $HOME).
mb=$(git -C "$wt" merge-base "$BASE" HEAD); from="${DELTA_FROM:-$mb}"
tmp=$(mktemp)
{
  cat "$PROMPT"
  printf '\n---\n\n## Change under review: %s at commit %s\n' "$job" "$head"
  [ "$from" != "$mb" ] && echo "Delta review: only changes since $from."
  printf '\n## Spec\n\n'; cat "$spec"
  printf '\n## Commit log\n\n'; git -C "$wt" log --oneline "$from..HEAD"
  printf '\n## Diff stat\n\n'; git -C "$wt" diff --stat "$from" HEAD
  printf '\n## Full diff\n\n```diff\n'; git -C "$wt" diff "$from" HEAD; printf '```\n'
} | perl -pe 's/\Q$ENV{HOME}\E/~/g' > "$tmp"
mv "$tmp" "$OFFICE/briefs/$job.md"

# 3. Two reviewers from families other than the builder's.
picked=()
for r in $REVIEWERS; do
  [ "${r%%:*}" = "$bfam" ] && continue
  picked+=("$r"); [ "${#picked[@]}" -eq 2 ] && break
done
[ "${#picked[@]}" -eq 2 ] || { ended "STOPPED (need two reviewer families other than $bfam)"; exit 1; }
for r in "${picked[@]}"; do
  REVIEW_CWD="$wt" nohup bash "$HERE/run-review.sh" "$r" "$job" "$OFFICE/briefs/$job.md" > /dev/null 2>&1 &
done

# 4. Receipts at the exact same commit on every test host (each queues on its host's lock).
if [ "$RECEIPTS" = now ]; then
  for h in $TEST_HOSTS; do
    nohup bash "$HERE/receipt-remote.sh" "$h" "$wt" "$head" "$job" > /dev/null 2>&1 &
  done
  rec="${TEST_HOSTS// /,}"
else
  rec="later (start after both reviews pass)"
fi

ended "STARTED reviews=$(IFS=,; echo "${picked[*]}") receipts=$rec head=${head:0:9}"
