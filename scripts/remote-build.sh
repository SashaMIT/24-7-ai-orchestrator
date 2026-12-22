#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: set PLACES and the REMOTE_BUILD_ settings in lab.env.
# remote-build.sh: run a build or test command for a local work folder on a
# bigger machine, uncommitted edits included, and give back its output and
# exit code. For builders' daily compiles; the proof before a merge is still
# receipt-remote.sh, which tests one exact commit.
#
#   bash scripts/remote-build.sh <ssh-host> <work-folder> <command>
#   bash scripts/remote-build.sh STUDIO_1_HOST ~/code/worktrees/login 'cargo test -p login'
#
# Every rule here is the answer to a fault we had (docs/07, docs/22):
# 1. Wait first, then copy. We once copied and then waited. Edits made
#    during the wait looked older than the build, so the build tool repeated
#    its last result, and we read old results as green for two hours.
# 2. Copy by content, and do not carry file times over. A changed file gets
#    the build machine's own time, so the build tool sees that it is new.
# 3. Never ask the remote machine where to copy to. A dropped connection
#    answers with nothing, and a copy that deletes extra files then aims at
#    the wrong folder. The target is worked out here and checked against a
#    fixed pattern right before the copy, and a remote folder this script
#    did not make is never touched.
# 4. No silent local build. When the machine cannot be used, this says so in
#    one sentence and stops with its own exit code.
#
# Exit code: the command's own, or
#   75  no free place in time          90  machine not reachable, or connection lost
#   91  refused (see the sentence)     92  the copy failed
#   93  cut off at REMOTE_BUILD_MAX_SEC
# None of these is a test result. A command that itself ends with one of them
# is reported as 1, so they always mean what is written here.
# One line per run goes to $OFFICE/remote-build.log.
#
# Not sent: REMOTE_BUILD_EXCLUDES. An excluded folder also keeps its content on
# the remote side, which is how the build folder survives from run to run.
# The copies stay on the machine: clean them like any build folder.
# After a lost connection the command may run on there until the time limit.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ROOT="${REMOTE_BUILD_ROOT:-lab-builds}"             # last part must be "lab-builds"; relative = the remote home
EXCLUDES="${REMOTE_BUILD_EXCLUDES:-/.git /target /node_modules /.env}"   # a leading / means: top of the work folder
MAX_SEC="${REMOTE_BUILD_MAX_SEC:-7200}"             # 0 would mean no limit, so it is refused
SSH_OPTS="-o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=30 -o ServerAliveCountMax=4"
# The only shape a target may ever have. No empty value, no "..", no bare root fits it.
TARGET_RE='^(/([A-Za-z0-9_-][A-Za-z0-9._-]*/)*)?lab-builds/[A-Za-z0-9][A-Za-z0-9._-]*-[0-9]+$'

host="${1:-}"; folder="${2:-}"; name="?"; head="?"
asked="${REMOTE_BUILD_ASKED:-$(date +%s)}"; begun=$(date +%s)
finish() {   # finish <exit code> <word> [sentence]: the one log line, and the sentence for the caller
  mkdir -p "$OFFICE"
  echo "$(date '+%Y-%m-%d %H:%M') remote-build ${host:-?} $name head=$head $2 exit=$1 waited=$((begun - asked))s took=$(( $(date +%s) - begun ))s${3:+ ($3)}" >> "$OFFICE/remote-build.log"
  [ -z "${3:-}" ] || echo "remote-build: $3" >&2
  exit "$1"
}
refuse() { finish 91 REFUSED "$*"; }

case "$MAX_SEC" in ""|0*|*[!0-9]*) refuse "REMOTE_BUILD_MAX_SEC must be a number of seconds above 0" ;; esac
[ $# -ge 3 ] || refuse "usage: remote-build.sh <ssh-host> <work-folder> <command>"
shift 2
case "$host" in ""|-*|*[!A-Za-z0-9._@-]*) host="?"; refuse "bad host name" ;; esac
[ -n "$folder" ] && folder=$(cd "$folder" 2>/dev/null && pwd -P) || refuse "no such work folder"
top=$(git -C "$folder" rev-parse --show-toplevel 2>/dev/null)
[ -n "$top" ] && [ "$folder" -ef "$top" ] || refuse "not the top of a git work folder"
if [ $# -eq 1 ]; then cmd="$1"; else cmd=$(printf '%q ' "$@"); fi

# Worked out here, never asked for: a readable name plus a number made from the full path.
name=$(basename "$folder" | tr -c 'A-Za-z0-9._\n' '-' | sed 's/^[^A-Za-z0-9]*//' | cut -c1-40)
name="${name:-work}-$(printf '%s' "$folder" | cksum | cut -d' ' -f1)"
target="$ROOT/$name"
safe_target() { [[ "$target" =~ $TARGET_RE ]]; }
safe_target || refuse "the target does not have the one allowed shape; check REMOTE_BUILD_ROOT"

# An excluded folder that holds tracked files would leave the remote side with old source.
set -f; ex=(--exclude='/.lab-build-*')
for e in $EXCLUDES; do
  ex+=(--exclude="$e")
  case "$e" in /*) g="${e#/}" ;; *) g="**/$e" ;; esac
  [ -z "$(git -C "$folder" ls-files -- ":(glob)${g%/}" ":(glob)${g%/}/**" | head -1)" ] \
    || { set +f; refuse "'$e' is in REMOTE_BUILD_EXCLUDES but holds tracked files"; }
done
set +f

# Rule 1: a place first. This script starts again under the lock and only then copies.
if [ "${PLACE_LOCK_HELD:-}" != "$host|$folder" ]; then
  REMOTE_BUILD_ASKED="$asked" bash "$HERE/place-lock.sh" --folder "$folder" "$host" bash "$0" "$host" "$folder" "$cmd" &
  pl=$!
  trap 'kill -TERM "$pl" 2>/dev/null' TERM INT HUP      # pass a stop on, then wait for the clean end
  while :; do wait "$pl"; rc=$?; kill -0 "$pl" 2>/dev/null || break; done
  [ "$rc" -eq 75 ] && finish 75 NO-PLACE "no free place on $host in time; nothing was built"
  [ "$rc" -eq 78 ] && refuse "place-lock.sh did not start; see its message above"
  exit "$rc"   # the run itself has already written its line
fi

# shellcheck disable=SC2086  # SSH_OPTS is a list of words
on_host() { ssh $SSH_OPTS "$host" "$@"; }
unreachable="$host cannot be reached; nothing was built, here or there"

# Make the folder, or prove that an existing one is ours: only we leave this marker.
on_host "mkdir -p '$target' && cd '$target' && { [ -e .lab-build-folder ] || { [ -z \"\$(ls -A)\" ] && touch .lab-build-folder; } || exit 91; }" < /dev/null
case $? in
  0) ;;
  255) finish 90 UNREACHABLE "$unreachable" ;;
  91) refuse "$target on $host exists and was not made by this script" ;;
  *) refuse "cannot make $target on $host" ;;
esac

# What is about to be copied, in one number: an edit during the run is then reported.
snapshot() { { git -C "$folder" rev-parse HEAD; git -C "$folder" diff HEAD; git -C "$folder" status --porcelain; } 2>/dev/null | cksum; }
head=$(git -C "$folder" rev-parse --short HEAD 2>/dev/null || echo none)
[ -z "$(git -C "$folder" status --porcelain)" ] || head="$head+edits"
before=$(snapshot)

# Rule 2: --checksum compares content; there is no -t (or -a), so times are not copied.
# Rule 3: the check stands directly before the one command that deletes.
safe_target || refuse "unsafe target"
rsync -rlp --checksum --delete "${ex[@]}" -e "ssh $SSH_OPTS" "$folder/" "$host:$target/" < /dev/null
rc=$?
if [ "$rc" -ne 0 ]; then
  on_host true < /dev/null 2>/dev/null; [ $? -eq 255 ] && finish 90 UNREACHABLE "$unreachable"
  finish 92 COPY-FAILED "the copy to $host failed (rsync exit $rc); nothing was built"
fi

# Stopped from outside: stop the command on the remote machine too.
trap 'on_host "kill -TERM -- -\$(cat $target/.lab-build-pid)" < /dev/null 2>/dev/null; finish 143 STOPPED "stopped; no result"' TERM INT HUP

# What runs over there. It travels as an argument, not on standard input: a shell that reads
# its script from a stream shares that stream with everything it starts.
# - The time limit is an alarm inside the command's own process. It survives exec, so there is
#   no timer beside the command that could be forgotten. (The added "exit" keeps bash itself
#   as the holder of the alarm.)
# - The command gets its own process group, and what is left of it is killed at the end: one
#   forgotten helper would keep ssh open for ever.
# shellcheck disable=SC2016  # nothing in it is meant to expand here
remote='cd "$1" || exit 91
set -m
perl -e "alarm shift @ARGV; exec @ARGV or die" "$3" bash -c "$2
exit \$?" < /dev/null & tp=$!
echo "$tp" > .lab-build-pid
SECONDS=0
wait "$tp" 2>/dev/null; rc=$?
kill -KILL -- -"$tp" 2>/dev/null
rm -f .lab-build-pid
[ "$rc" -eq 142 ] && [ "$SECONDS" -ge $(($3 - 1)) ] && exit 93
case "$rc" in 75|78|9[0-3]|255) rc=1 ;; esac   # these codes belong to the wrapper
exit "$rc"'
q() { printf "'%s' " "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }   # quoting that every login shell understands
on_host "bash -l -c $(q "$remote")remote-build $(q "$target")$(q "$cmd")$(q "$MAX_SEC")" < /dev/null &
run=$!
wait "$run"; rc=$?
trap - TERM INT HUP

late=""; [ "$(snapshot)" = "$before" ] || late="the work folder changed during the run: this result is about the older text"
case "$rc" in
  0)   finish 0 OK "$late" ;;
  255) finish 90 UNREACHABLE "the connection to $host was lost during the run; there is no result" ;;
  91)  refuse "the copy on $host is gone" ;;
  93)  finish 93 CUT-OFF "cut off after $MAX_SEC seconds; there is no result" ;;
  *)   finish "$rc" FAILED "$late" ;;
esac
