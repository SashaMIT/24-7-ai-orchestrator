#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: set PLACES in lab.env before use.
# place-lock.sh: like queue-lock.sh, for a machine that can carry several
# heavy jobs at once. The machine gets N places; a job waits for a free
# one, runs, and gives it back.
#
#   bash scripts/place-lock.sh [--folder <work-folder>] <machine> <command> [args...]
#   bash scripts/place-lock.sh --folder ~/code/worktrees/login STUDIO_1_HOST ./build.sh
#   bash scripts/place-lock.sh --status [machine...]     who holds what, who waits
#
#   PLACES="STUDIO_1_HOST=6 LINUX_HOST=3"   in lab.env; a machine not named has 1
#
# Problem it solves: our first version marked a place with a folder and a
# file holding the job's process id. After a change, jobs left one file
# behind, the folder could not be removed, and half of the places of a
# large machine stayed "taken" for an hour with nobody in them. The sign
# was a line of waiting jobs beside an idle machine (docs/22).
#
# So a place here is a kernel lock on a file. The kernel frees it when its
# holder dies, however it dies. The files stay for ever and mean nothing by
# themselves: never delete them, and never read "file exists" as "taken".
#
# Two jobs never get a place for the same work folder on one machine: the
# second would build while the first changes the files. It waits, and takes
# no place while it waits. The folder is --folder, or the current one.
#
# Good to know:
# - Use queue-lock.sh OR place-lock.sh for a machine. They do not see each
#   other: a job from one runs beside jobs from the other.
# - <machine>.hold and <machine>.shrink-wanted pause it, as in queue-lock.sh.
# - Waiting jobs try again every few seconds, so they are not served
#   strictly in order.
# - To stop a job, send TERM to place-lock.sh; it passes the signal on.
#   After a "kill -9" the place is free but the command may still run.
# Exit code: the command's own; 75 = no place in time, nothing was run;
# 78 = wrong use or wrong settings, nothing was run.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
LOCKDIR="${PLACE_LOCKDIR:-$OFFICE/locks}"          # sandboxed builders must be able to write here
PLACES="${PLACES:-}"
PLACE_WAIT_MAX_MIN="${PLACE_WAIT_MAX_MIN:-720}"    # every wait has an end; 0 = wait for ever
PLACE_POLL_SEC="${PLACE_POLL_SEC:-5}"

die() { echo "place-lock: $*" >&2; exit 78; }
usage() { die "usage: place-lock.sh [--folder <dir>] <machine> <command> [args...] | --status [machine...]"; }
command -v flock >/dev/null 2>&1 || command -v perl >/dev/null 2>&1 || die "need flock (Linux) or perl (macOS)"

# Lock an open file without waiting. Both ways are the same kernel lock (flock) that lockf
# uses. Perl does it on macOS, because older versions of lockf cannot lock an open file.
try_lock() {
  if command -v flock >/dev/null 2>&1; then flock -n "$1"
  else perl -MFcntl=:flock -e 'open(my $f, "+<&=", $ARGV[0]) or exit 2; exit(flock($f, LOCK_EX | LOCK_NB) ? 0 : 1)' "$1"; fi
}
held() { [ -e "$1" ] && ! ( exec 9<>"$1"; try_lock 9 ); }   # is somebody holding this file's lock?

places_of() {   # how many places does this machine have?
  local p
  for p in $PLACES; do [ "${p%=*}" = "$1" ] && { echo "${p##*=}"; return; }; done
  echo 1
}
check_name() { case "$1" in ""|-*|*[!A-Za-z0-9._@-]*) die "bad machine name '$1'" ;; esac; }

status() {
  local m="$1" n i f used=0 waiting=0
  n=$(places_of "$m")
  for ((i = 1; i <= 99; i++)); do
    f="$LOCKDIR/$m.place-$i.lock"
    [ "$i" -le "$n" ] || [ -e "$f" ] || break
    if held "$f"; then used=$((used + 1)); echo "$m place $i: $(cat "$f")"
    elif [ "$i" -le "$n" ]; then echo "$m place $i: free"; fi
  done
  for f in "$LOCKDIR/$m.wait-"*.lock; do
    [ -e "$f" ] || continue
    if held "$f"; then waiting=$((waiting + 1)); echo "$m waiting: $(cat "$f")"
    else rm -f "$f"; fi          # its job is gone
  done
  [ -e "$LOCKDIR/$m.hold" ] && echo "$m is on hold: $LOCKDIR/$m.hold"
  echo "$m: $used of $n places in use, $waiting waiting"
}

if [ "${1:-}" = --status ]; then
  shift
  mkdir -p "$LOCKDIR" || exit 78
  if [ $# -eq 0 ]; then   # every machine named in PLACES or seen in the lock folder
    # shellcheck disable=SC2046
    set -- $( { for p in $PLACES; do echo "${p%=*}"; done
                for f in "$LOCKDIR"/*.place-1.lock; do [ -e "$f" ] && basename "$f" .place-1.lock; done; } | sort -u)
  fi
  for m in "$@"; do check_name "$m"; status "$m"; done
  exit 0
fi

folder="$PWD"
if [ "${1:-}" = --folder ]; then folder="${2:-}"; shift 2 2>/dev/null || usage; fi
[ $# -ge 2 ] || usage
machine="$1"; shift
check_name "$machine"
folder=$(cd "$folder" 2>/dev/null && pwd -P) || die "no such work folder"   # real path: a link is the same folder
n=$(places_of "$machine")
case "$n" in ""|0|*[!0-9]*) die "PLACES gives '$machine' a bad number of places: '$n'" ;; esac

# A command that already holds a place must not wait for a second one: with all places
# taken by such commands, everybody would wait for ever.
if [ -n "${PLACE_LOCK_HELD:-}" ]; then
  [ "$PLACE_LOCK_HELD" = "$machine|$folder" ] && exec "$@"
  die "this command already holds a place ($PLACE_LOCK_HELD); start the second one outside it"
fi

mkdir -p "$LOCKDIR" && [ -w "$LOCKDIR" ] || die "cannot write to $LOCKDIR (set PLACE_LOCKDIR)"
note() { echo "pid=$$ since=$(date '+%Y-%m-%d_%H:%M:%S') folder=$folder command=$(printf '%s' "$*" | tr '\n' ' ' | cut -c1-80)"; }

# Three open files: 7 = "I am waiting", 8 = the work folder, 9 = the place. Every child
# starts with them closed, so a helper that outlives the job cannot keep a place.
waitf="$LOCKDIR/$machine.wait-$$.lock"
exec 7<>"$waitf" 8<>"$LOCKDIR/$machine.folder-$(printf '%s' "$folder" | cksum | cut -d' ' -f1).lock" || die "cannot open the lock files"
try_lock 7; note "$@" > "$waitf"
trap 'rm -f "$waitf"' EXIT
trap 'exit 143' TERM INT HUP

paused() {
  [ -e "$LOCKDIR/$machine.hold" ] || { [ -e "$LOCKDIR/$machine.shrink-wanted" ] && [ "${QUEUE_LOCK_PRIORITY:-0}" != 1 ]; }
}
asked=$(date +%s); have_folder=0; place=0
while :; do
  if ! paused && { [ "$have_folder" = 1 ] || try_lock 8; }; then
    have_folder=1
    for ((i = 1; i <= n; i++)); do
      exec 9<>"$LOCKDIR/$machine.place-$i.lock"
      if try_lock 9; then place=$i; break; fi
      exec 9>&-
    done
    [ "$place" -gt 0 ] && break
  fi
  if [ "$PLACE_WAIT_MAX_MIN" -gt 0 ] && [ $(( $(date +%s) - asked )) -ge $((PLACE_WAIT_MAX_MIN * 60)) ]; then
    echo "place-lock: no free place on $machine after $PLACE_WAIT_MAX_MIN min; nothing was run" >&2
    exit 75
  fi
  sleep "$PLACE_POLL_SEC" 7>&- 8>&- 9>&-
done
note "$@" > "$LOCKDIR/$machine.place-$place.lock"   # for --status only; the lock is what counts
rm -f "$waitf"; exec 7>&-; trap - EXIT

child=""
trap '[ -n "$child" ] && kill -TERM "$child" 2>/dev/null' TERM INT HUP
PLACE_LOCK_HELD="$machine|$folder" "$@" <&0 8>&- 9>&- &
child=$!
while :; do   # a signal ends "wait" early: wait again until the command is really gone
  wait "$child"; rc=$?
  kill -0 "$child" 2>/dev/null || break
done
exit "$rc"
