#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the lock folder to your lab before use.
# queue-lock.sh: run a command while holding a named lock, so heavy jobs
# on one machine queue up instead of overlapping.
#
#   bash scripts/queue-lock.sh <lock-name> <command> [args...]
#   bash scripts/queue-lock.sh GPU_HOST ./my-long-model-job.sh
#
# receipt-remote.sh and run-review.sh already take their own host lock;
# do not wrap them again with the same name, or they wait on themselves.
#
# Use one lock per machine, named after it. Waiters block until the lock
# is free, then run in turn.
#
# Why lockf/flock: they are kernel locks. If the holder dies, the lock is
# released at once. A lock made of a folder or a file you create by hand
# can outlive a crashed job and stop every queue behind it all night.
#
# To wait for a job, wait on its lock or its process id, never on
# "pgrep -f <name>": a name search can match unrelated command lines,
# including the waiting command itself.
# =====================================================================
set -euo pipefail

OFFICE="${OFFICE:-$HOME/office}"
LOCKDIR="$OFFICE/locks"

if [ $# -lt 2 ]; then
  echo "usage: $0 <lock-name> <command> [args...]" >&2
  exit 2
fi
name="$1"; shift
case "$name" in */*|"") echo "queue-lock: bad lock name '$name'" >&2; exit 2 ;; esac

mkdir -p "$LOCKDIR"
lock="$LOCKDIR/$name.lock"
touch "$lock"

echo "queue-lock: waiting for '$name' (pid $$): $*" >&2

# Two flags let the orchestrator pause a machine's queue without killing anything:
#   $LOCKDIR/<name>.hold         every job waits (machine broken, disk full, maintenance)
#   $LOCKDIR/<name>.shrink-wanted ordinary jobs wait so a disk cleanup can go next;
#                                 run the cleanup with QUEUE_LOCK_PRIORITY=1
# Remove the flag to let the queue move again. Check a flag's age if a queue seems stuck.
while [ -e "$LOCKDIR/$name.hold" ] || { [ -e "$LOCKDIR/$name.shrink-wanted" ] && [ "${QUEUE_LOCK_PRIORITY:-0}" != 1 ]; }; do
  sleep 20
done

if command -v lockf >/dev/null 2>&1; then
  # macOS / BSD: -k keeps the lock file after the command ends; waits by default.
  exec lockf -k "$lock" "$@"
elif command -v flock >/dev/null 2>&1; then
  # Linux (util-linux): waits by default.
  exec flock "$lock" "$@"
else
  echo "queue-lock: need lockf (macOS/BSD) or flock (Linux)" >&2
  exit 1
fi
