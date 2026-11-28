#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the grace period and checks to your lab before use.
# idle-alarm.sh: runs heartbeat-check.sh --peek every minute and exits (waking
# the orchestrator) when one problem (an idle worker family or low disk)
# has lasted longer than GRACE_MIN. Idle machines are wasted money.
#
# Each problem has its own timer, so a newly idle lane is not "old" just
# because another one was. A lane paused on purpose (touch
# $OFFICE/paused/<family>, for example after its daily quota share) is
# skipped by heartbeat-check.sh, so it causes no wake storm.
#
# Start it with Claude Code's background-task feature, never with &.
# Re-arm it in the same turn every time it fires.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
HERE="$(cd "$(dirname "$0")" && pwd)"
PIDFILE="$OFFICE/alarms/idle-alarm.pid"
GRACE_MIN="${GRACE_MIN:-5}"

mkdir -p "$OFFICE/alarms"
if [ -e "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  echo "idle-alarm: already running as pid $(cat "$PIDFILE")"; exit 0
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

seen=""   # lines of "<epoch first seen><TAB><problem key>"; fresh each time it is armed

while :; do
  now=$(date +%s); next=""; old=""
  problems=$(bash "$HERE/heartbeat-check.sh" --peek | grep -E '^ACTION (idle-worker|disk-low)' || true)
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    key=$(echo "$p" | cut -d' ' -f1-3)   # "ACTION idle-worker: codex" or "ACTION disk-low: 23"
    case "$key" in "ACTION disk-low:"*) key="ACTION disk-low:" ;; esac
    since=$(printf '%s\n' "$seen" | awk -F'\t' -v k="$key" '$2 == k {print $1; exit}')
    [ -n "$since" ] || since=$now
    next="$next$since	$key
"
    [ $((now - since)) -ge $((GRACE_MIN * 60)) ] && old="$old$p
"
  done <<< "$problems"
  seen="$next"
  if [ -n "$old" ]; then
    echo "idle-alarm: for over ${GRACE_MIN} min:"
    printf '%s' "$old"
    echo "idle-alarm: assign work (or pause the lane on purpose), then re-arm this alarm."
    exit 0
  fi
  sleep 60
done
