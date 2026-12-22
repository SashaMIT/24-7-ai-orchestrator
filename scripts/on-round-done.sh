#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the check command, reviewers and test hosts before use.
# on-round-done.sh: when a build round ends with committed work,
#   1. compile-check the committed head (builders sometimes report green
#      on code that does not compile),
#   2. write one review brief: strict prompt + spec + log + diff,
#   3. start two reviews from two families other than the builder's,
#   4. start a full-suite receipt on every test host at the same commit
#      (the default), or leave receipts for the orchestrator to start after
#      both reviews pass (--receipts later, when test hosts are scarce).
#
#   bash scripts/on-round-done.sh <builder-family> <job> <worktree> [spec] [options]
#     --delta-from <commit>   review only the changes since a head that already passed
#     --receipts later        do not start receipts now
#     --focus "<question>"    what the reviewers should look at hardest, and what is already
#                             decided. Ask a question; never suggest the verdict (docs/22)
#     --base <ref>            what this branch is stacked on (run-build.sh passes it); without
#                             it, the branch's recorded lab base, then BASE from lab.env
#   The family is the AI family (cursor, codex, deepseek, glm), never a kind like local-omp.
#   Settings (CHECK_CMD, REVIEWERS, TEST_HOSTS, ...) come from $OFFICE/lab.env.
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
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
CHECK_CMD="${CHECK_CMD:-}"   # for example 'cargo check --locked --all-targets' or 'npm run build'
# Reviewer slots in order of preference, cloud or local; the first two families that are
# not the builder's are picked. Add more families as fallbacks.
REVIEWERS="${REVIEWERS:-gemini:gemini-fast deepseek:local-SPARKS}"
# How many reviewer families each change needs: 2 is the rule; 1 only for a one-Mac Tier 1
# lab with a single other family (docs/01, "Your choice: how many reviewers").
MIN_REVIEWERS="${MIN_REVIEWERS:-2}"
TEST_HOSTS="${TEST_HOSTS:-STUDIO_1_HOST LINUX_HOST}"
RECEIPTS="${RECEIPTS:-now}"
BASE="${BASE:-origin/main}"
PROMPT="${PROMPT:-$OFFICE/templates/review-prompt.md}"

DELTA_FROM="${DELTA_FROM:-}"
pos=(); BASE_ARG=""; FOCUS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --delta-from) DELTA_FROM="${2:-}"; shift 2 2>/dev/null || shift ;;
    --receipts)   RECEIPTS="${2:-}"; shift 2 2>/dev/null || shift ;;
    --base)       BASE_ARG="${2:-}"; shift 2 2>/dev/null || shift ;;
    --focus)      FOCUS="${2:-}"; shift 2 2>/dev/null || shift ;;
    *)            pos+=("$1"); shift ;;
  esac
done
bfam="${pos[0]:-}"; job="${pos[1]:-}"; wt="${pos[2]:-}"; spec="${pos[3]:-$OFFICE/specs/${job:-none}.md}"
bfam="${bfam%%:*}"   # accept family:kind, compare families only
ended() { echo "$(date '+%Y-%m-%d %H:%M') ended: ROUND ${job:-?} $*" >> "$ALERTS"; }
[ -n "$wt" ] || { ended "STOPPED (usage: on-round-done.sh <family> <job> <worktree> [spec] [options])"; exit 1; }
if [ -n "$BASE_ARG" ]; then BASE="$BASE_ARG"
else b=$(git -C "$wt" config "branch.$(git -C "$wt" rev-parse --abbrev-ref HEAD 2>/dev/null).labBase" 2>/dev/null) && [ -n "$b" ] && BASE="$b"; fi
case "$RECEIPTS" in now|later) ;; *) ended "STOPPED (--receipts must be now or later)"; exit 1 ;; esac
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
  [ -n "$FOCUS" ] && printf '\n## Look hardest at this\n\n%s\n\nReview everything else as usual.\n' "$FOCUS"
  printf '\n## Spec\n\n'; cat "$spec"
  printf '\n## Commit log\n\n'; git -C "$wt" log --oneline "$from..HEAD"
  printf '\n## Diff stat\n\n'; git -C "$wt" diff --stat "$from" HEAD
  printf '\n## Full diff\n\n```diff\n'; git -C "$wt" diff "$from" HEAD; printf '```\n'
} | perl -pe 's/\Q$ENV{HOME}\E/~/g' > "$tmp"
mv "$tmp" "$OFFICE/briefs/$job.md"

# 3. Two reviewers from families other than the builder's.
picked=(); fams=" "
for r in $REVIEWERS; do
  f="${r%%:*}"
  [ "$f" = "$bfam" ] && continue                       # never the builder's own family
  case "$fams" in *" $f "*) continue ;; esac            # one reviewer per family
  picked+=("$r"); fams="$fams$f "; [ "${#picked[@]}" -ge "$MIN_REVIEWERS" ] && break
done
[ "${#picked[@]}" -ge "$MIN_REVIEWERS" ] \
  || { ended "STOPPED (need $MIN_REVIEWERS reviewer families other than $bfam; found ${#picked[@]})"; exit 1; }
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
