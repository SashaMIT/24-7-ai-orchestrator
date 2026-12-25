#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt FINDINGS to where your workers write their notes.
# finding-watch.sh: rings when a worker writes down a finding, while the
# worker goes on. Without it a cause sits in a note until the job ends.
#
# Tell every builder and investigator in the brief: "write the cause into
# findings/<job>.md the moment you know it, before you repair it".
#
# Once a minute it looks at the notes. A note that is new or has grown, and
# has then been quiet for SETTLE_SEC, gives one line in alerts.log with the
# first new line of text. FINDING is an urgent word in alert-watch.sh, so
# it wakes the orchestrator at once.
#
# It needs no discipline from the worker beyond writing the note, and it
# keeps its place in state/, so nothing is lost or told twice after a restart.
#   finding-watch.sh           run for ever (start it like the other loops)
#   finding-watch.sh --once    one look, for a test or from the heartbeat
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ALERTS="$OFFICE/alerts.log"
FINDINGS="${FINDINGS:-$OFFICE/findings}"       # folder with one note per job
FINDINGS_GLOB="${FINDINGS_GLOB:-*.md}"
SETTLE_SEC="${SETTLE_SEC:-60}"                 # a note is told when nobody wrote to it for this long
seen="$OFFICE/state/findings"
mkdir -p "$FINDINGS" "$seen" "$OFFICE/running"

look() {
  local f name now old line
  while IFS= read -r -d '' f; do
    name=$(basename "$f"); now=$(wc -l < "$f" | tr -d ' ')
    old=$(cat "$seen/$name" 2>/dev/null || echo 0)
    [ "$now" -eq "$old" ] && continue
    [ $(( $(date +%s) - $(perl -e 'print +(stat shift)[9]' "$f") )) -ge "$SETTLE_SEC" ] || continue
    if [ "$now" -lt "$old" ]; then old=0; fi    # written anew: tell it from the top
    # The first new line that says something: no heading marks, no empty lines, no table rules.
    line=$(tail -n "+$((old + 1))" "$f" | sed -E 's/^[#>*[:space:]-]+//' | grep -m1 -E '[[:alnum:]]{3}' | cut -c1-200)
    echo "$now" > "$seen/$name.new" && mv "$seen/$name.new" "$seen/$name"
    # failed-check.sh rings for its own notes.
    case "$name" in ci-*) continue ;; esac
    [ -z "$line" ] || echo "$(date '+%Y-%m-%d %H:%M') FINDING $name: $line" >> "$ALERTS"
  done < <(find "$FINDINGS" -maxdepth 1 -type f -name "$FINDINGS_GLOB" -print0)
}

if [ "${1:-}" = --once ]; then look; exit 0; fi
pidfile="$OFFICE/running/finding-watch.pid"
if [ -e "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then echo "finding-watch: already running"; exit 0; fi
echo $$ > "$pidfile"; trap 'rm -f "$pidfile"' EXIT
# The first start in a lab that has notes already: they are old news.
if [ -z "$(ls -A "$seen")" ]; then
  while IFS= read -r -d '' f; do wc -l < "$f" | tr -d ' ' > "$seen/$(basename "$f")"; done \
    < <(find "$FINDINGS" -maxdepth 1 -type f -name "$FINDINGS_GLOB" -print0)
fi
while :; do look; sleep 60; done
