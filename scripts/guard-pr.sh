#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt to your repo and merge rules before use.
# gh flags change between versions: check `gh pr --help`.
# guard-pr.sh: walk one pull request from green CI to merged, and write
# exactly one MERGED or STOP line to the alert log.
#   1. check the PR head is the exact commit the receipts tested
#   2. wait for CI: required checks registered, then all passed (inside the deadline)
#   3. mark the PR ready (out of draft)
#   4. enqueue it in the merge queue
#   5. watch until merged; on any problem, write STOP and exit
#
#   bash scripts/guard-pr.sh <pr-number> <expected-head-sha>
#   bash scripts/launch.sh guard-pr.sh 123 4be1c0a9...   # detached; REPO_SLUG comes from $OFFICE/lab.env
#
# Run it only after the other gates passed (two reviews, Mac and Linux
# receipts at this exact head). CI cannot see reviews.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ALERTS="$OFFICE/alerts.log"
REPO_SLUG="${REPO_SLUG:-}"                 # e.g. YOUR_ORG/YOUR_REPO
GUARD_MAX_HOURS="${GUARD_MAX_HOURS:-10}"               # give up (STOP) after this long, measured from start

pr="${1:-}"; want="${2:-}"
say() { echo "$(date '+%Y-%m-%d %H:%M') ended: GUARD pr-${pr:-?} $*" >> "$ALERTS"; }
[ -n "$want" ] || { say "STOP (usage: guard-pr.sh <pr-number> <expected-head-sha>)"; exit 1; }
[ -n "$REPO_SLUG" ] || { say "STOP (REPO_SLUG not set)"; exit 1; }
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"   # gh lives here on macOS; launchd's PATH omits it
# One watcher per PR, visible to the heartbeat and to lab-ctl.sh stop / pr-dequeue.
mkdir -p "$OFFICE/running"; pidf="$OFFICE/running/guard__pr-$pr.pid"
if [ -e "$pidf" ] && kill -0 "$(cut -d' ' -f1 "$pidf")" 2>/dev/null; then
  echo "guard-pr: PR $pr already has a watcher (pid $(cut -d' ' -f1 "$pidf"))" >&2; exit 0
fi
echo "$$ -" > "$pidf"; trap 'rm -f "$pidf"' EXIT
gh_pr() { gh pr view "$pr" -R "$REPO_SLUG" --json "$1" -q "$2" 2>/dev/null; }
deadline=$(( $(date +%s) + GUARD_MAX_HOURS * 3600 ))

# GitHub can answer empty for a moment, especially just after a push: retry before judging.
head=""
for _ in 1 2 3 4 5; do head=$(gh_pr headRefOid .headRefOid); [ -n "$head" ] && break; sleep 60; done
case "$head" in
  "$want"*) ;;
  "") say "STOP (could not read the PR head)"; exit 1 ;;
  *)  say "STOP (head moved: ${head:0:9} is not the tested ${want:0:9}; new receipts needed)"; exit 1 ;;
esac

# Wait for the required checks, inside the same deadline. Just after a push GitHub may
# list no checks yet: that means "not registered", not "green". A cancelled check
# counts as a failure. (bucket values: pass, fail, pending, skipping, cancel.)
while :; do
  [ "$(date +%s)" -lt "$deadline" ] || { say "STOP (CI not finished after ${GUARD_MAX_HOURS}h)"; exit 1; }
  b=$(gh pr checks "$pr" -R "$REPO_SLUG" --required --json bucket -q '[.[].bucket] | join(" ")' 2>/dev/null)
  case " $b " in
    "  ") ;;                                            # nothing registered yet: wait
    *" fail "*|*" cancel "*) say "STOP (CI failed or was cancelled; read the failing job's log before re-arming)"; exit 1 ;;
    *" pending "*) ;;                                   # still running
    *) break ;;                                         # every required check passed or skipped
  esac
  sleep 60
done

gh pr ready "$pr" -R "$REPO_SLUG" > /dev/null 2>&1 || true   # already ready is fine

# With a merge queue enabled, this adds the PR to the queue once its checks are green.
# Without a merge queue on a repo that allows several merge methods, set
# MERGE_METHOD=--squash (or --merge, --rebase), or gh cannot choose on its own.
# shellcheck disable=SC2086  # MERGE_METHOD is empty or one flag
gh pr merge "$pr" -R "$REPO_SLUG" --auto ${MERGE_METHOD:-} > /dev/null 2>&1 \
  || { say "STOP (could not enqueue in the merge queue)"; exit 1; }

# Watch until merged. Neither queued nor waiting to queue, yet open = the queue's run failed.
# (GraphQL field names: check GitHub's docs if your plan or API version differs.)
q='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){pullRequest(number:$n){
  state isInMergeQueue autoMergeRequest{enabledAt}}}}'
while [ "$(date +%s)" -lt "$deadline" ]; do
  state=""; inq=""; auto=""   # an empty answer from GitHub is transient: just poll again
  read -r state inq auto < <(gh api graphql -f query="$q" -F o="${REPO_SLUG%%/*}" -F r="${REPO_SLUG#*/}" \
    -F n="$pr" --jq '.data.repository.pullRequest | "\(.state) \(.isInMergeQueue) \(.autoMergeRequest != null)"' 2>/dev/null)
  case "$state" in
    MERGED) say "MERGED (head ${want:0:9})"; exit 0 ;;
    CLOSED) say "STOP (PR was closed without merging)"; exit 1 ;;
  esac
  if [ "$state" = OPEN ] && [ "$inq" = false ] && [ "$auto" = false ]; then
    say "STOP (left the merge queue unmerged; read the failed merge_group job)"; exit 1
  fi
  sleep 120
done
say "STOP (not merged after ${GUARD_MAX_HOURS}h; check the queue)"
exit 1
