#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt to your repo before use. Needs gh with a token that
# can enqueue pull requests.
# mq-feeder.sh: pace GitHub's merge queue so it never jams.
#
# Problem it solves: if every guard enqueues its pull request the moment
# CI is green, the queue fills with many entries at once. Each entry
# needs its own CI run, they all compete for the same runners, and the
# entry at the front can wait past the queue's time limit and be thrown
# out (then you re-add it by hand, and it jams again).
#
# What it does: guards do not enqueue. They add "PR HEAD" to a wanted
# list (priority order, highest first). This loop keeps at most MAX
# entries in the real queue, adds the next wanted PR when a slot frees,
# re-adds any that were dropped, and removes PRs that merged, closed,
# changed head or now conflict (their guard re-asks after a refresh).
# A queue run that fails only on cancelled jobs or tests in the known-flakes
# list has its failed jobs re-run once, and the entry keeps its place.
#
#   bash scripts/launch.sh mq-feeder.sh          # detached, runs forever
#   bash scripts/mq-feeder.sh want 123 <sha>     # what a guard calls instead of enqueueing
#
# Pair it with queue settings that build few groups at once and wait
# long enough for your slowest runners (we use 2 groups and 360 minutes).
# =====================================================================
set -uo pipefail
OFFICE="${OFFICE:-$HOME/office}"
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
REPO_SLUG="${REPO_SLUG:-}"                     # e.g. YOUR_ORG/YOUR_REPO
BASE="${MQ_BASE_BRANCH:-main}"                 # the branch the queue merges into
MAX="${MQ_MAX:-3}"                             # most entries in the real queue at once
W="$OFFICE/mq-wanted.txt"; A="$OFFICE/alerts.log"
say() { echo "$(date '+%d %b %H:%M') MQ: $*" >> "$A"; }
[ -n "$REPO_SLUG" ] || { echo "REPO_SLUG not set" >&2; exit 1; }
touch "$W"

# A guard asks for its PR. A re-armed guard (after a refresh) REPLACES
# the old line: keeping the old head makes the loop see "head changed"
# and drop the new request, silently killing the new guard.
if [ "${1:-}" = want ]; then
  pr=$2 head=$3
  { grep -v "^$pr " "$W" || true; } > "$W.tmp.$$"
  echo "$pr $head" >> "$W.tmp.$$"; mv "$W.tmp.$$" "$W"
  exit 0
fi

owner=${REPO_SLUG%%/*} name=${REPO_SLUG#*/}
queued() {
  gh api graphql -f query="{repository(owner:\"$owner\",name:\"$name\"){mergeQueue(branch:\"$BASE\"){entries(first:50){nodes{pullRequest{number}}}}}}" \
    -q '.data.repository.mergeQueue.entries.nodes[].pullRequest.number' 2>/dev/null
}
drop() { sed -i.bak "/^$1 /d" "$W" && rm -f "$W.bak"; }

# A queue entry whose run failed. Dropping it makes GitHub rebuild every group behind it, so the
# pull requests behind lose their finished checks. If the run failed ONLY on cancelled jobs or on
# tests named in the known-flakes list, re-run its failed jobs once and leave the entry in place.
# Anything else, or a second failure of the same run, drops it and cancels its run.
FLAKES="${MQ_KNOWN_FLAKES:-$OFFICE/known-flakes.txt}"   # one test name per line; each is a debt with a fix in progress
SEEN="$OFFICE/state/mq-reruns"; mkdir -p "$OFFICE/state"; touch "$SEEN"
failed_entries() {
  gh api graphql -f query="{repository(owner:\"$owner\",name:\"$name\"){mergeQueue(branch:\"$BASE\"){entries(first:50){nodes{state pullRequest{number}}}}}}" \
    -q '.data.repository.mergeQueue.entries.nodes[]|select(.state=="UNMERGEABLE")|.pullRequest.number' 2>/dev/null
}
only_flakes() {   # run id -> 0 when every failed job failed only on known-flaky tests (or none failed: only cancelled)
  local jid t ft
  for jid in $(gh api "repos/$REPO_SLUG/actions/runs/$1/jobs?per_page=100" \
      -q '.jobs[]|select(.conclusion=="failure" or .conclusion=="timed_out")|.id' 2>/dev/null); do
    ft=$(gh api "repos/$REPO_SLUG/actions/jobs/$jid/logs" 2>/dev/null | grep -oE "${MQ_FAILED_TEST_RE:-test [^ ]+ \.\.\. FAILED}" | awk '{print $2}' | sed 's/.*:://' | sort -u)
    [ -n "$ft" ] || return 1                      # a failed job with no named failing test: not a flake
    for t in $ft; do grep -qx "$t" "$FLAKES" 2>/dev/null || return 1; done
  done
  return 0
}
handle_failed() {
  local pr qr qid qat id
  for pr in $(failed_entries); do
    qr=$(gh run list -R "$REPO_SLUG" --event merge_group -L 30 --json databaseId,headBranch,attempt \
      -q "[.[]|select(.headBranch|startswith(\"gh-readonly-queue/$BASE/pr-$pr-\"))][0]|\"\(.databaseId) \(.attempt)\"" 2>/dev/null)
    qid=${qr% *}; qat=${qr#* }
    if [ -n "$qid" ] && [ "$qat" = 1 ] && ! grep -qx "$qid" "$SEEN" && only_flakes "$qid" \
       && gh run rerun "$qid" -R "$REPO_SLUG" --failed > /dev/null 2>&1; then
      echo "$qid" >> "$SEEN"; say "#$pr queue run failed only on cancelled or known-flaky jobs; re-ran them once, entry kept in place"
      continue
    fi
    id=$(gh pr view "$pr" -R "$REPO_SLUG" --json id -q .id 2>/dev/null) || continue
    gh api graphql -f query='mutation($id:ID!){dequeuePullRequest(input:{id:$id}){clientMutationId}}' -f id="$id" > /dev/null 2>&1 || continue
    [ -n "$qid" ] && gh run cancel "$qid" -R "$REPO_SLUG" > /dev/null 2>&1      # a dequeue does not stop its run
    drop "$pr"; say "#$pr failed in the merge queue (not a known flake, or a second failure); removed: look at it"
  done
}

while :; do
  handle_failed
  Q=$(queued) || { sleep 120; continue; }
  n=$(printf '%s\n' "$Q" | grep -c '[0-9]' || true)
  while read -r pr head; do
    [ -n "$pr" ] || continue
    st=$(gh pr view "$pr" -R "$REPO_SLUG" --json state,headRefOid,mergeStateStatus \
      -q '"\(.state) \(.headRefOid) \(.mergeStateStatus)"' 2>/dev/null) || continue
    set -- $st
    case $1 in
      MERGED) say "#$pr merged"; drop "$pr"; continue;;
      CLOSED) say "#$pr closed; removed"; drop "$pr"; continue;;
    esac
    printf '%s\n' "$Q" | grep -qx "$pr" && continue          # already queued
    [ "$n" -lt "$MAX" ] || continue                           # no free slot yet
    [ "$2" = "$head" ] || { say "#$pr head changed; its guard must re-ask"; drop "$pr"; continue; }
    [ "$3" = DIRTY ] && { say "#$pr conflicts with $BASE; refresh it first"; drop "$pr"; continue; }
    id=$(gh pr view "$pr" -R "$REPO_SLUG" --json id -q .id)
    gh api graphql -f query='mutation($id:ID!,$h:GitObjectID!){enqueuePullRequest(input:{pullRequestId:$id,expectedHeadOid:$h}){mergeQueueEntry{state}}}' \
      -f id="$id" -f h="$head" > /dev/null 2>&1 && { n=$((n+1)); say "#$pr added to the queue ($n of $MAX)"; }
  done < "$W"
  sleep 120
done
