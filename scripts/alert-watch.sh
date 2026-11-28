#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt paths and timings to your lab before use.
# alert-watch.sh: waits for new lines in the alert log, prints them, exits.
#
# Start it with Claude Code's background-task feature (NOT with &, nohup
# or disown). Claude Code tells the session when a background command
# exits, so the exit is what wakes the orchestrator.
#
# Re-arm it in the same turn every time it fires. It exits by design.
# =====================================================================
set -euo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
PIDFILE="$OFFICE/alarms/alert-watch.pid"
MAX_HOURS="${MAX_HOURS:-6}"      # wake anyway after this long, as a check-in
SETTLE_SEC="${SETTLE_SEC:-3}"    # let a burst of lines land before printing

mkdir -p "$OFFICE/alarms"
touch "$ALERTS"

# Only one watcher at a time: if another copy is alive, say so and exit.
if [ -e "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  echo "alert-watch: already running as pid $(cat "$PIDFILE")"
  exit 0
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

start=$(wc -l < "$ALERTS" | tr -d ' ')
deadline=$(( $(date +%s) + MAX_HOURS * 3600 ))

while :; do
  now=$(wc -l < "$ALERTS" | tr -d ' ')
  if [ "$now" -gt "$start" ]; then
    sleep "$SETTLE_SEC"
    echo "alert-watch: new alert lines (since line $start):"
    tail -n +"$((start + 1))" "$ALERTS"
    echo "alert-watch: handle EVERY line above, then re-arm this watcher."
    exit 0
  fi
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "alert-watch: no alerts for ${MAX_HOURS}h. Check in, run heartbeat-check.sh, re-arm."
    exit 0
  fi
  sleep 5
done
