#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt paths and timings to your lab before use.
# gh-cache-guard.sh: hourly watch over your repository's GitHub Actions
# cache and over repeated failures on the main branch.
#
# Why: GitHub keeps 10 GB of Actions cache per repository. When a new
# entry pushes the total over, GitHub silently deletes the entries used
# longest ago. If the only copy of a pinned binary lives in that cache,
# and a rebuild no longer gives the same bytes, every CI run fails until
# someone notices. In our lab that stopped all merges for hours.
#
# What it does, once an hour:
#  1. Writes an ALERT when the cache passes CACHE_ALERT_BYTES (default
#     8 GB), so you trim before GitHub starts deleting.
#  2. Deletes OLDER duplicates only: entries whose key differs from a
#     newer entry just by a trailing run id (9+ digits). Keys matching
#     CACHE_KEEP_RE are never touched.
#  3. Writes an ALERT when the same CI job failed on the last two pushes
#     to MAIN_BRANCH, because merge-queue runs will keep failing until it
#     is fixed.
#
# The cache is a speed-up, not storage: keep a permanent copy of every
# pinned binary (a release asset fetched by SHA-256) as well.
#
# Start it detached so it outlives the orchestrator session, for example
# with scripts/launch.sh. Needs: gh (logged in), awk, sort.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
R="${REPO_SLUG:?set REPO_SLUG in lab.env}"
ALERTS="$OFFICE/alerts.log"
SEEN="$OFFICE/state/cache-guard.seen"
MAIN_BRANCH="${MAIN_BRANCH:-main}"
CI_WORKFLOW="${CI_WORKFLOW:-ci.yml}"
CACHE_ALERT_BYTES="${CACHE_ALERT_BYTES:-8000000000}"
CACHE_KEEP_RE="${CACHE_KEEP_RE:-^(engine-|pinned-)}"   # keys never pruned
IGNORE_JOBS_RE="${IGNORE_JOBS_RE:-^(required|cancel-on-failure)$}"   # summary jobs
INTERVAL_SEC="${INTERVAL_SEC:-3600}"
mkdir -p "$OFFICE/state"; touch "$SEEN"

alert() { echo "$(date '+%d %b %H:%M') ALERT $*" >> "$ALERTS"; }
once() { grep -qxF "$1" "$SEEN" && return 1; echo "$1" >> "$SEEN"; }

while true; do
  used=$(gh api "repos/$R/actions/cache/usage" -q '.active_caches_size_in_bytes' 2>/dev/null)
  if [ -n "$used" ]; then
    # 2. prune older duplicates (same key apart from a trailing run id)
    gh api --paginate "repos/$R/actions/caches?per_page=100" \
        -q '.actions_caches[] | [.id, .created_at, .key] | @tsv' 2>/dev/null |
      awk -F'\t' -v keep="$CACHE_KEEP_RE" '$3 !~ keep && $3 ~ /-[0-9]{9,}$/ {
          fam = $3; sub(/-[0-9]{9,}$/, "", fam); print fam "\t" $2 "\t" $1 }' |
      sort -t$'\t' -k1,1 -k2,2r | awk -F'\t' 'seen[$1]++ { print $3 }' |
      while read -r id; do
        gh api -X DELETE "repos/$R/actions/caches/$id" >/dev/null 2>&1 &&
          echo "$(date '+%d %b %H:%M') cache-guard: deleted older duplicate cache $id" >> "$ALERTS"
      done
    # 1. alert before GitHub starts evicting (once a day)
    if [ "$used" -gt "$CACHE_ALERT_BYTES" ] && once "over-$(date +%Y%m%d)"; then
      alert "CTO: GitHub cache at $((used / 1000000)) MB of 10,000 MB; GitHub deletes the least-recently-used entries next. Check pinned binaries have a permanent copy and trim large build caches."
    fi
  fi

  # 3. same job failing on the last two pushes to the main branch
  ids=$(gh run list -R "$R" --branch "$MAIN_BRANCH" --workflow "$CI_WORKFLOW" --event push --limit 2 \
          --json databaseId,conclusion -q '.[] | select(.conclusion=="failure") | .databaseId' 2>/dev/null |
        tr '\n' ' ' | sed 's/ *$//')
  if [ "$(echo $ids | wc -w | tr -d ' ')" = 2 ]; then
    for id in $ids; do
      gh run view "$id" -R "$R" --json jobs -q '.jobs[] | select(.conclusion=="failure") | .name' 2>/dev/null | sort -u
    done | sort | uniq -d | grep -v -E "$IGNORE_JOBS_RE" |
    while IFS= read -r job; do
      [ -n "$job" ] || continue
      once "main-fail-$job-${ids// /-}" &&
        alert "CTO: $MAIN_BRANCH failed '$job' on two pushes in a row (runs $ids). Merge-queue runs will keep failing until it is fixed; look now."
    done
  fi
  sleep "$INTERVAL_SEC"
done
