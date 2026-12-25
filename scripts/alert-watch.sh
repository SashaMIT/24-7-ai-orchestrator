#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt paths and timings to your lab before use.
# alert-watch.sh: waits until alerts.log has lines the orchestrator has
# not seen, prints them, records them as delivered, and exits.
#
# Start it with Claude Code's background-task feature (NOT with &, nohup
# or disown). Claude Code tells the session when a background command
# exits, so the exit is what wakes the orchestrator.
#
# The baseline is state/alerts.handled (the last line already delivered),
# not "the log as it is now", so a job that ends in the gap between this
# watcher exiting and being re-armed is never lost: the next watcher
# delivers it at once. Re-arm it in the same turn every time it fires.
#
# Batching: every wake costs the orchestrator a turn, so routine lines
# (a job ended, a review passed) are held and delivered together, at
# most BATCH_SEC after the first one arrives. Lines that match URGENT
# (a stop, a stall, a down alarm, a merge, a failed push, a red main,
# a finding, anything for the owner) wake it at once. Set BATCH_SEC=0 for the old
# wake-on-every-line behaviour.
# =====================================================================
set -euo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ALERTS="$OFFICE/alerts.log"
POINTER="$OFFICE/state/alerts.handled"
PIDFILE="$OFFICE/alarms/alert-watch.pid"
WATCH_MAX_HOURS="${WATCH_MAX_HOURS:-6}"      # wake anyway after this long, as a check-in
SETTLE_SEC="${SETTLE_SEC:-3}"    # let a burst of lines land before printing
BATCH_SEC="${BATCH_SEC:-900}"    # hold routine lines up to 15 minutes
URGENT="${URGENT:-STOP|STALLED|DOWN|OWNER|MERGED|MAIN RED|FINDING|refused|push failed|not started}"

mkdir -p "$OFFICE/alarms" "$OFFICE/state"
touch "$ALERTS"

# Only one watcher at a time: if another copy is alive, say so and exit.
if [ -e "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  echo "alert-watch: already running as pid $(cat "$PIDFILE")"
  exit 0
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

count() { wc -l < "$ALERTS" | tr -d ' '; }
[ -s "$POINTER" ] || count > "$POINTER"     # first run ever: do not replay old history
start=$(cat "$POINTER")
[ "$(count)" -ge "$start" ] || start=0       # the log was rotated: start from its top
deadline=$(( $(date +%s) + WATCH_MAX_HOURS * 3600 ))
first_seen=0

while :; do
  now=$(count)
  [ "$now" -ge "$start" ] || start=0     # the log was rotated while we waited: read from its top
  if [ "$now" -gt "$start" ]; then
    [ "$first_seen" -gt 0 ] || first_seen=$(date +%s)
    if ! sed -n "$((start + 1)),${now}p" "$ALERTS" | grep -Eq "$URGENT" \
       && [ $(( $(date +%s) - first_seen )) -lt "$BATCH_SEC" ]; then
      sleep 5; continue                    # routine only: keep collecting
    fi
    sleep "$SETTLE_SEC"; now=$(count)
    echo "alert-watch: new alert lines ($((start + 1)) to $now):"
    sed -n "$((start + 1)),${now}p" "$ALERTS"
    echo "$now" > "$POINTER.tmp" && mv "$POINTER.tmp" "$POINTER"   # delivered
    echo "alert-watch: handle EVERY line above, then re-arm this watcher."
    exit 0
  fi
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "alert-watch: no alerts for ${WATCH_MAX_HOURS}h. Check in, run heartbeat-check.sh, re-arm."
    exit 0
  fi
  sleep 5
done
