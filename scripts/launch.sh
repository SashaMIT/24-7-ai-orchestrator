#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the list of scripts to your lab before use.
# launch.sh: start one of the lab scripts DETACHED, so a long build (hours),
# a review, a receipt or a PR guard survives a session restart and never
# blocks the orchestrator's turn. Called as one allow-listed command
# (Bash(bash scripts/launch.sh:*)); "nohup ... &" in front of a script would
# not match the allow list and would wait for approval at night.
#
#   bash scripts/launch.sh run-build.sh cursor feature-x-r2 specs/feature-x-r2.md
#   bash scripts/launch.sh guard-pr.sh 123 4be1c0a9...
#
# The launched script writes its own pid file in $OFFICE/running/ and its own
# ended: line, so the heartbeat, alarms and lab-ctl.sh stop see it as usual.
# Its terminal output goes to $OFFICE/logs/launch-<script>-<time>.log.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
HERE="$(cd "$(dirname "$0")" && pwd)"
name="${1:-}"
case "$name" in
  run-build.sh|run-review.sh|on-round-done.sh|receipt-remote.sh|remote-build.sh|guard-pr.sh|disk-guard.sh|failed-check.sh|finding-watch.sh) ;;
  *) echo "launch: only run-build, run-review, on-round-done, receipt-remote, remote-build, guard-pr, disk-guard, failed-check and finding-watch can be launched" >&2; exit 1 ;;
esac
shift
mkdir -p "$OFFICE/logs"
out="$OFFICE/logs/launch-${name%.sh}-$(date +%Y%m%d-%H%M%S).log"
nohup bash "$HERE/$name" "$@" > "$out" 2>&1 < /dev/null &
echo "launched $name as pid $! (output: $out)"
