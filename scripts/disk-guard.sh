#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the floor, the folder patterns and the mode before use.
# disk-guard.sh: keep free space above a floor by removing REGENERABLE
# build folders only. Run it every 15 minutes from a launch agent, a
# systemd timer or cron, outside the Claude session, so cleanup never
# waits on an approval prompt. Its ACTION lines go to alerts.log, so they
# reach the orchestrator even when nobody reads this script's output.
#
#   bash scripts/disk-guard.sh          report only: an ACTION line when low
#   bash scripts/disk-guard.sh --clean  also removes idle build folders until above the floor
#
# Your standing brief must say that removing these build folders is
# allowed. Anything else on disk needs the owner's yes.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ALERTS="$OFFICE/alerts.log"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"   # launchd's PATH omits Homebrew tools
DISK_FLOOR_GB="${DISK_FLOOR_GB:-40}"
MODE="${MODE:-report}"; [ "${1:-}" = --clean ] && MODE=clean
# Space-separated glob patterns of build-output folders that are safe to delete and
# rebuild. The patterns themselves must not contain spaces; matched paths may.
CLEAN_GLOB="${CLEAN_GLOB:-$HOME/code/worktrees/*/target $HOME/code/worktrees/*/node_modules/.cache}"
QUIET_MIN="${QUIET_MIN:-15}"   # skip folders written to in the last N minutes
# Very low on space: a shorter quiet time, so idle folders go before the disk fills. Safe only
# because a work folder with ANY process in it is skipped whole (below).
LOW_GB="${LOW_GB:-10}"; QUIET_MIN_LOW="${QUIET_MIN_LOW:-5}"
WORKTREES="${WORKTREES:-$HOME/code/worktrees}"   # the parent of every work folder (its real path, as lsof prints it)

free_gb() { df -Pk "${1:-$OFFICE}" | awk 'NR==2 {print int($4/1048576)}'; }
log() { echo "$(date '+%Y-%m-%d %H:%M') disk-guard $*" | tee -a "$ALERTS"; }

free=$(free_gb)
[ "$free" -lt "$DISK_FLOOR_GB" ] || exit 0
log "ACTION disk-low: ${free} GB free (floor $DISK_FLOOR_GB)"
[ "$MODE" = clean ] || exit 0

# Without lsof we cannot tell whether a folder is in use, so refuse to clean (fail closed).
command -v lsof > /dev/null || { log "ACTION disk-guard: lsof not installed, refusing to clean"; exit 1; }
quiet="$QUIET_MIN"; [ "$free" -lt "$LOW_GB" ] && quiet="$QUIET_MIN_LOW"

# One build can write to several build folders of the same work folder (a test step copying
# from one into another). Judging each folder alone once removed one while the build still
# used it. So a work folder is busy if any process names it or works anywhere inside it.
busy_work_folder() {
  case "$1" in "$WORKTREES"/*) ;; *) return 1 ;; esac
  local rest="${1#"$WORKTREES"/}"; local w="$WORKTREES/${rest%%/*}"
  pgrep -f -- "$w(/| |\$)" > /dev/null 2>&1 && return 0
  local c; while IFS= read -r c; do case "$c" in "$w"|"$w"/*) return 0 ;; esac
  done < <(lsof -a -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')
  return 1
}

# Candidates, largest first, one path per line (paths with spaces stay whole).
# shellcheck disable=SC2086  # CLEAN_GLOB must expand into folders
for p in $CLEAN_GLOB; do
  [ -d "$p" ] && printf '%s\t%s\n' "$(du -sk "$p" 2>/dev/null | cut -f1)" "$p"
done | sort -rn | cut -f2- | while IFS= read -r d; do
  [ -d "$d" ] || continue

  # Never touch a git folder: a main repository's .git is a directory, a linked
  # worktree's .git is a file, and either one holds history you cannot rebuild.
  [ -e "$d/.git" ] && continue

  # Skip every build folder of a work folder while anything runs in that work folder.
  busy_work_folder "$d" && continue

  # Skip anything written recently: a build or test may be using it.
  [ -n "$(find "$d" -mmin -"$quiet" -print -quit 2>/dev/null)" ] && continue

  # Skip anything a process has open or is working in. Build tools often run
  # without naming their folder on the command line, so check open files.
  lsof +D "$d" > /dev/null 2>&1 && continue

  size=$(du -sh "$d" 2>/dev/null | cut -f1)
  rm -rf "$d" && log "removed idle build folder $d ($size)"
  free=$(free_gb)
  [ "$free" -ge "$DISK_FLOOR_GB" ] && { log "back above floor: ${free} GB free"; exit 0; }
done

free=$(free_gb)
[ "$free" -ge "$DISK_FLOOR_GB" ] || log "ACTION disk-low: still ${free} GB free after cleaning; the orchestrator must look"
