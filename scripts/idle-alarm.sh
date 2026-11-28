#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the grace period and checks to your lab before use.
# idle-alarm.sh: runs heartbeat-check.sh every minute and exits (waking
# the orchestrator) when a worker has been idle, or the disk low, for
# longer than GRACE_MIN. Idle machines are wasted money.
#
# Start it with Claude Code's background-task feature, never with &.
# Re-arm it in the same turn every time it fires.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PIDFILE="$OFFICE/alarms/idle-alarm.pid"
GRACE_MIN="${GRACE_MIN:-5}"

mkdir -p "$OFFICE/alarms"
if [ -e "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  echo "idle-alarm: already running as pid $(cat "$PIDFILE")"; exit 0
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

first_seen=""   # when the current problem was first seen (epoch seconds)

while :; do
  # Only idle workers and low disk count here; other ACTION lines are the heartbeat's job.
  problems=$(bash "$HERE/heartbeat-check.sh" | grep -E '^ACTION (idle-worker|disk-low)' || true)
  if [ -z "$problems" ]; then
    first_seen=""
  else
    [ -n "$first_seen" ] || first_seen=$(date +%s)
    if [ $(( $(date +%s) - first_seen )) -ge $(( GRACE_MIN * 60 )) ]; then
      echo "idle-alarm: for over ${GRACE_MIN} min:"
      echo "$problems"
      echo "idle-alarm: assign work now, then re-arm this alarm."
      exit 0
    fi
  fi
  sleep 60
done
