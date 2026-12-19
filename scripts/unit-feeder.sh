#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the families, floor and paths to your lab before use.
# unit-feeder.sh: keep a floor of builders busy from a short list of
# units that are ready to start.
#
# Problem it solves: fix rounds only start when a review comes back. When
# reviews run slow, nothing new starts, and builder slots sit empty until a
# person notices. In our lab half the slots were empty for hours (docs/07).
#
# The orchestrator's job becomes keeping $OFFICE/ready-units.txt stocked.
# One unit per line, in priority order, only units that depend on nothing
# unmerged (or name the branch they stack on):
#   <family>|<job>|<spec.md>|<optional base ref>
#   cursor|login-r1|/path/to/specs/login-r1.md|origin/main
#
#   bash scripts/launch.sh unit-feeder.sh        # detached, runs forever
#
# Started lines move to ready-units.started. An empty list raises one alert
# an hour; the heartbeat also flags it (check 9).
# =====================================================================
set -uo pipefail
OFFICE="${OFFICE:-$HOME/office}"
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
FAMS="${BUILDER_FAMILIES:-cursor codex}"     # families whose running builds count
FLOOR="${BUILDER_FLOOR:-4}"                  # start a unit when fewer builds than this are running
Q="$OFFICE/ready-units.txt"; A="$OFFICE/alerts.log"
mkdir -p "$OFFICE/running" "$OFFICE/alarms" "$OFFICE/state"; echo $$ > "$OFFICE/alarms/unit-feeder.pid"; touch "$Q"
exec < /dev/null
busy() {
  local n=0 f
  for fam in $FAMS; do
    for f in "$OFFICE/running/${fam}__"*.pid; do
      [ -e "$f" ] && kill -0 "$(cut -d' ' -f1 "$f")" 2>/dev/null && n=$((n+1))
    done
  done
  echo "$n"
}
while :; do
  n=$(busy)
  if [ "$n" -lt "$FLOOR" ] && [ -s "$Q" ]; then
    IFS='|' read -r fam job spec base < "$Q"
    # Take the line off the list BEFORE starting, so a crash cannot start it twice.
    tail -n +2 "$Q" > "$Q.tmp.$$" && mv "$Q.tmp.$$" "$Q"
    echo "$fam|$job|$spec|${base:-}" >> "$OFFICE/ready-units.started"
    if [ -z "$fam" ] || [ -z "$job" ] || [ ! -f "$spec" ]; then
      echo "$(date '+%Y-%m-%d %H:%M') ALERT unit-feeder: skipped a bad line ($fam|$job|$spec)" >> "$A"; continue
    fi
    if ls "$OFFICE/running/"*"__$job.pid" > /dev/null 2>&1 || grep -q "ended: BUILD $job " "$A" 2>/dev/null; then
      echo "$(date '+%Y-%m-%d %H:%M') unit-feeder: skipped $job (already started)" >> "$A"; continue
    fi
    echo "$(date '+%Y-%m-%d %H:%M') unit-feeder: $n of $FLOOR builders busy; starting $job on $fam" >> "$A"
    bash "$HERE/launch.sh" run-build.sh "$fam" "$job" "$spec" ${base:+"$base"} > /dev/null 2>&1
    sleep 120; continue          # let the build take its slot before counting again
  fi
  if [ ! -s "$Q" ] && [ -z "$(find "$OFFICE/state/unit-feeder-empty" -mmin -60 2>/dev/null)" ]; then
    touch "$OFFICE/state/unit-feeder-empty"
    echo "$(date '+%Y-%m-%d %H:%M') ALERT unit-feeder: ready-units.txt is empty; add the next units that can start now" >> "$A"
  fi
  sleep 120
done
