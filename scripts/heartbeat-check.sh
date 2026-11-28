#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt names, paths and limits to your lab before use.
# heartbeat-check.sh: one pass over the lab. Prints one "ACTION ..." line
# per problem and nothing when all is well. Run every 15 minutes.
#   heartbeat-check.sh              print ACTION lines (for the session)
#   heartbeat-check.sh --to-alerts  also append them to alerts.log (for launchd)
# It relies on the pid-file convention used by the other templates:
#   $OFFICE/running/<family>__<job>.pid  holds "<pid> <log path>"
#   $OFFICE/alarms/<alarm>.pid           holds "<pid>"
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
POINTER="$OFFICE/state/alerts.handled"   # orchestrator writes the last line number it handled
FAMILIES="${FAMILIES:-cursor codex gemini deepseek}"   # worker families that should always be busy
ALARMS="${ALARMS:-alert-watch idle-alarm}"              # alarms that must be running
DISK_FLOOR_GB="${DISK_FLOOR_GB:-40}"
STUCK_MIN="${STUCK_MIN:-45}"            # job log unchanged this long = stuck
SKIP_STUCK="${SKIP_STUCK:-}"            # space-separated job names that wait by design
REPO_SLUG="${REPO_SLUG:-}"              # e.g. YOUR_ORG/YOUR_REPO to check main's CI with gh

mkdir -p "$OFFICE/running" "$OFFICE/alarms" "$OFFICE/state"
out=()
act() { out+=("ACTION $*"); }

# 1. Idle workers, dead jobs and stuck jobs, from pid files (never pgrep -f on names).
for fam in $FAMILIES; do
  busy=0
  for f in "$OFFICE/running/${fam}__"*.pid; do
    [ -e "$f" ] || continue
    job=$(basename "$f" .pid)
    read -r pid log < "$f"
    if ! kill -0 "$pid" 2>/dev/null; then
      act "dead-job: $job (pid $pid gone, no ended line?)"; continue
    fi
    busy=1
    case " $SKIP_STUCK " in *" ${job#*__} "*) continue ;; esac
    if [ -n "${log:-}" ] && [ -n "$(find "$log" -mmin +"$STUCK_MIN" 2>/dev/null)" ]; then
      act "stuck-job: $job log unchanged for over $STUCK_MIN min"
    fi
  done
  [ "$busy" = 1 ] || act "idle-worker: $fam has no running job"
done

# 2. Alarms that should be running.
for a in $ALARMS; do
  f="$OFFICE/alarms/$a.pid"
  if [ ! -e "$f" ] || ! kill -0 "$(cat "$f")" 2>/dev/null; then
    act "alarm-down: $a is not running (restart it with the background-task feature)"
  fi
done

# 3. Disk space where the office lives (add your build disk if different).
free_gb=$(df -Pk "$OFFICE" | awk 'NR==2 {print int($4/1048576)}')
[ "$free_gb" -ge "$DISK_FLOOR_GB" ] || act "disk-low: ${free_gb} GB free (floor $DISK_FLOOR_GB)"

# 4. Alerts the orchestrator has not handled yet.
total=$( [ -f "$ALERTS" ] && wc -l < "$ALERTS" | tr -d ' ' || echo 0 )
handled=$(cat "$POINTER" 2>/dev/null || echo 0)
[ "$total" -le "$handled" ] || act "unhandled-alerts: $((total - handled)) new lines since last handled"

# 5. Optional: main's latest CI run (needs the gh CLI, logged in by you).
if [ -n "$REPO_SLUG" ] && command -v gh >/dev/null; then
  c=$(gh run list -R "$REPO_SLUG" --branch main --limit 1 --json conclusion -q '.[0].conclusion' 2>/dev/null)
  case "$c" in failure|cancelled|timed_out) act "main-ci-red: latest main run is $c" ;; esac
fi

# Print, and optionally append to the alert log so alert-watch.sh wakes the session.
for line in "${out[@]+"${out[@]}"}"; do
  echo "$line"
  [ "${1:-}" = "--to-alerts" ] && echo "$(date '+%Y-%m-%d %H:%M') heartbeat $line" >> "$ALERTS"
done
exit 0
