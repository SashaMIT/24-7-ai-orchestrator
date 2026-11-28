#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the floor, the folder pattern and the mode before use.
# disk-guard.sh: keep free space above a floor by removing REGENERABLE
# build folders only. Run it every 15 minutes from a launch agent or cron,
# outside the Claude session, so cleanup never waits on an approval prompt.
#
#   disk-guard.sh            report only: prints an ACTION line when low
#   MODE=clean disk-guard.sh  also removes idle build folders until above the floor
#
# Your standing brief must say that removing these build folders is
# allowed. Anything else on disk needs the owner's yes.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
FLOOR_GB="${FLOOR_GB:-40}"
MODE="${MODE:-report}"
# Build-output folders that are safe to delete and rebuild. Adapt to your toolchain.
CLEAN_GLOB="${CLEAN_GLOB:-$HOME/code/worktrees/*/target $HOME/code/worktrees/*/node_modules/.cache}"
QUIET_MIN="${QUIET_MIN:-15}"   # skip folders written to in the last N minutes

free_gb() { df -Pk "${1:-$OFFICE}" | awk 'NR==2 {print int($4/1048576)}'; }
log() { echo "$(date '+%Y-%m-%d %H:%M') disk-guard $*" | tee -a "$ALERTS"; }

free=$(free_gb)
[ "$free" -lt "$FLOOR_GB" ] || exit 0
echo "ACTION disk-low: ${free} GB free (floor $FLOOR_GB)"
[ "$MODE" = clean ] || exit 0

# Largest candidates first.
# shellcheck disable=SC2086  # CLEAN_GLOB must expand into folders
for d in $(du -sk $CLEAN_GLOB 2>/dev/null | sort -rn | awk '{print $2}'); do
  [ -d "$d" ] || continue

  # Never touch a folder holding a .git directory: a main repository's .git
  # holds the history of every worktree linked to it.
  [ -d "$d/.git" ] && continue

  # Skip anything written recently: a build or test may be using it.
  [ -n "$(find "$d" -mmin -"$QUIET_MIN" -print -quit 2>/dev/null)" ] && continue

  # Skip anything a process has open or is working in. Build tools often run
  # without naming their folder on the command line, so check open files.
  lsof +D "$d" > /dev/null 2>&1 && continue

  size=$(du -sh "$d" 2>/dev/null | awk '{print $1}')
  rm -rf "$d" && log "removed idle build folder $d ($size)"
  free=$(free_gb)
  [ "$free" -ge "$FLOOR_GB" ] && { log "back above floor: ${free} GB free"; exit 0; }
done

log "ACTION disk-low: still ${free} GB free after cleaning; the orchestrator must look"
