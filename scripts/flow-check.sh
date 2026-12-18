#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt paths, queue size and thresholds to your lab before use.
# flow-check.sh: run from your heartbeat. Checks that work FLOWS through
# the pipeline, not only that every machine is busy.
#
# Why: our heartbeat and idle alarm asked "is each machine busy?". On one
# day every machine looked busy while hours were lost between steps:
#   - test machines waited for a second, slower reviewer before testing;
#   - merge-queue runs kept our self-hosted runners after their pull
#     requests had left the queue;
#   - fix rounds waited hours for a review of a version already rejected;
#   - the slowest CI job used one of two idle runners;
#   - the merge queue was capped lower than CI could carry.
# None of these show up as an idle machine. Each check below prints an
# ACTION line for the orchestrator; the first one also fixes itself.
#
# Needs: gh (signed in), an alert log, a "wanted" list of PRs ready for the
# merge queue (see mq-feeder.sh), and a lock folder per build slot.
# =====================================================================
set -u
REPO=${REPO:?set REPO=owner/name}
BRANCH=${BRANCH:-main}
QUEUE_MAX=${QUEUE_MAX:-5}
ALERTS=${ALERTS:-$HOME/lab/alerts.log}
WANTED=${WANTED:-$HOME/lab/mq-wanted.txt}
LOCKS=${LOCKS:-$HOME/lab/locks}            # one folder per busy build slot
NOMERGE_HOURS=${NOMERGE_HOURS:-3}
OWNER=${REPO%/*}; NAME=${REPO#*/}; NOW=$(date +%s)

QUEUED=$(gh api graphql -f query="{repository(owner:\"$OWNER\",name:\"$NAME\"){mergeQueue(branch:\"$BRANCH\"){entries(first:50){nodes{pullRequest{number}}}}}}" \
  -q '.data.repository.mergeQueue.entries.nodes[].pullRequest.number' 2>/dev/null)

# 1. (fixes itself) A merge-queue run for a PR that is no longer queued still holds runners: cancel it.
#    Taking a PR out of the queue does NOT stop its run.
for row in $(gh run list -R "$REPO" --event merge_group -L 20 --json databaseId,status,headBranch \
      -q '.[]|select(.status!="completed")|"\(.databaseId):\(.headBranch|capture("pr-(?<n>[0-9]+)").n)"' 2>/dev/null); do
  id=${row%%:*}; pr=${row#*:}
  echo "$QUEUED" | grep -qx "$pr" && continue
  gh run cancel "$id" -R "$REPO" >/dev/null 2>&1 && echo "$(date '+%d %b %H:%M') flow-check: cancelled stale merge-queue run $id (#$pr left the queue)" >> "$ALERTS"
done

# 2. A self-hosted runner is idle while jobs wait for a self-hosted runner (labels wrong, or a runner unhealthy).
IDLE=$(gh api "repos/$REPO/actions/runners" -q '[.runners[]|select(.status=="online" and (.busy|not))|.name]|join(" ")' 2>/dev/null)
WAITING=0
for id in $(gh api "repos/$REPO/actions/runs?status=in_progress&per_page=30" -q '.workflow_runs[].id' 2>/dev/null); do
  n=$(gh api "repos/$REPO/actions/runs/$id/jobs?per_page=100" -q '[.jobs[]|select(.status=="queued" and ((.labels|index("self-hosted"))!=null))]|length' 2>/dev/null)
  WAITING=$((WAITING + ${n:-0}))
done
[ "$WAITING" -gt 0 ] && [ -n "$IDLE" ] && echo "ACTION: $WAITING CI job(s) wait for a self-hosted runner while these are idle: $IDLE"

# 3. The merge queue holds fewer PRs than it may while more are ready, or nothing has merged for hours.
QN=$(echo "$QUEUED" | grep -c . ); WN=$(grep -c . "$WANTED" 2>/dev/null || echo 0)
[ "$QN" -lt "$QUEUE_MAX" ] && [ "$WN" -gt "$QN" ] && echo "ACTION: merge queue holds $QN of $QUEUE_MAX while $WN PRs are on the wanted list: check the feeder"
LAST=$(grep -E "MERGED" "$ALERTS" 2>/dev/null | tail -1 | cut -c1-12)
LASTS=$(date -j -f "%d %b %H:%M" "$LAST" +%s 2>/dev/null || date -d "$LAST" +%s 2>/dev/null)
[ -n "$LASTS" ] && [ $((NOW - LASTS)) -gt $((NOMERGE_HOURS*3600)) ] && [ "$QN" -gt 0 ] && \
  echo "ACTION: no merge for $(( (NOW-LASTS)/3600 )) h with $QN PRs queued: read the queue runs"

# 4. Build slots have been full for a long time: builder capacity is the bottleneck.
SLOTS=$(ls "$LOCKS" 2>/dev/null | grep -c .)
[ -n "$(find "$LOCKS" -mindepth 1 -maxdepth 1 -mmin +45 2>/dev/null | head -1)" ] && \
  echo "ACTION: all $SLOTS build slots have been taken for 45+ minutes: add slots or another builder"
exit 0
