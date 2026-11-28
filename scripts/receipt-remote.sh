#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the test command, counts and limits before use.
# receipt-remote.sh: run the FULL test suite for one exact commit on a
# test machine, save a log and a summary, write one "ended: RECEIPT" line.
#
#   bash scripts/receipt-remote.sh <ssh-host> <repo-or-worktree> <commit> <job>
#   bash scripts/receipt-remote.sh STUDIO_1_HOST ~/code/worktrees/login HEAD login-r2
# TEST_CMD (for example 'cargo test --workspace --no-fail-fast') comes from $OFFICE/lab.env.
#
# The exact commit is sent with "git archive" over ssh into a fresh folder
# with its own build output, so uncommitted edits and a builder's folder can
# never leak in. The copy has no .git folder: tests that read git history run
# separately on a real checkout pinned to the same commit (docs/04).
# One heavy job per machine: this script queues on the host's lock, the same
# lock local model jobs on that host use.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
TEST_CMD="${TEST_CMD:-}"         # your FULL-suite command, never a name filter; runs on the host
MIN_TESTS="${MIN_TESTS:-100}"    # fewer results (and no failures) = INCOMPLETE, not green
MAX_MIN="${MAX_MIN:-240}"        # wall-clock cap for the whole suite
KEEP_REMOTE="${KEEP_REMOTE:-0}"  # 1 = keep the copy on the test machine (disks fill fast)
# Count patterns: the default fits cargo and pytest summaries ("N passed", "N failed").
# Runners that print suite AND test totals (Jest) need their own pattern, or counts double.
PASS_RE="${PASS_RE:-[0-9]+ passed}"; FAIL_RE="${FAIL_RE:-[0-9]+ failed}"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=30 -o ServerAliveCountMax=4)

host="${1:?ssh host}"; repo="${2:?repo or worktree}"; ref="${3:?commit}"; job="${4:?job}"
ended() { echo "$(date '+%Y-%m-%d %H:%M') ended: RECEIPT $job $host $*" >> "$ALERTS"; }
[ -n "$TEST_CMD" ] || { ended "REFUSED (TEST_CMD not set)"; exit 1; }

# Queue behind any other heavy run on this host.
if [ -z "${HOLDING_RECEIPT_LOCK:-}" ]; then
  export HOLDING_RECEIPT_LOCK=1
  exec bash "$HERE/queue-lock.sh" "$host" bash "$0" "$@"
fi

commit=$(git -C "$repo" rev-parse --verify "$ref^{commit}" 2>/dev/null) || { ended "REFUSED (unknown commit $ref)"; exit 1; }
short="${commit:0:12}"
mkdir -p "$OFFICE/receipts" "$OFFICE/running"
log="$OFFICE/receipts/$job-$host-$short.log"; summary="${log%.log}.txt"
rdir="receipts/$job-$short"   # relative to the remote user's home
pidf="$OFFICE/running/receipt__$job-$host.pid"
sp=""; cap=""
cleanup() {   # a killed or cut-off receipt must not leave ssh, the timer or the lock behind
  [ -n "$sp" ] && kill -TERM -- -"$sp" 2>/dev/null
  [ -n "$cap" ] && kill -TERM -- -"$cap" 2>/dev/null
  rm -f "$pidf"
}
echo "$$ $log" > "$pidf"   # the heartbeat sees a stuck receipt
trap cleanup EXIT; trap 'exit 143' INT TERM

# Probe with ssh, not ping. A failure may mean a new address or a sleeping machine.
"${SSH[@]}" "$host" true 2>/dev/null \
  || { ended "REFUSED (ssh failed: check for a moved address or sleep before calling it down)"; exit 1; }

git -C "$repo" archive --format=tar "$commit" \
  | "${SSH[@]}" "$host" "rm -rf '$rdir' && mkdir -p '$rdir' && tar -xf - -C '$rdir'" \
  || { ended "REFUSED (copy to host failed; disk full?)"; exit 1; }

echo "commit=$commit host=$host job=$job started=$(date '+%F %T') cmd=$TEST_CMD" > "$log"
start=$(date +%s)
# Quoted heredoc: nothing in it expands here. The folder, TEST_CMD and the cap travel
# as arguments ($1, $2, $3). The tests run AND are capped on the test machine, so a cut
# connection or a local kill cannot leave them running there for ever.
set -m
"${SSH[@]}" "$host" "bash -l -s -- $(printf '%q ' "$rdir" "$TEST_CMD" "$MAX_MIN")" >> "$log" 2>&1 <<'EOF' &
set -o pipefail
ulimit -n 10240 2>/dev/null || true   # macOS ssh sessions start with a low open-files limit
cd "$1" || exit 97
clock() { python3 -c 'import time; print("clock steady=%.0f wall=%.0f" % (time.monotonic(), time.time()))' 2>/dev/null || echo "clock wall=$(date +%s)"; }
clock   # steady vs wall clock at start and end: if they disagree, timing failures are suspect
T=$(command -v timeout || command -v gtimeout || true)
if [ -n "$T" ]; then "$T" --kill-after=60 "${3}m" bash -c "$2"; rc=$?
else   # no timeout tool: a background timer stops the run and its children
  bash -c "$2" & tp=$!
  ( sleep $(( $3 * 60 )); pkill -TERM -P "$tp"; kill -TERM "$tp" ) 2>/dev/null & kp=$!
  wait "$tp"; rc=$?; kill "$kp" 2>/dev/null
fi
if [ "$rc" -eq 124 ] || [ "$rc" -eq 143 ]; then echo "CUT-OFF after $3 min (on the test machine)"; fi
clock; exit "$rc"
EOF
sp=$!
# Local backstop, a little after the remote cap, in case the connection itself hangs.
( sleep $(( (MAX_MIN + 5) * 60 )); echo "CUT-OFF after ${MAX_MIN} min" >> "$log"; kill -TERM "$sp" 2>/dev/null ) &
cap=$!
set +m
wait "$sp"; rc=$?
kill -TERM -- -"$cap" 2>/dev/null; cap=""; sp=""
secs=$(( $(date +%s) - start ))

sum() { grep -Eo "$1" "$log" | grep -Eo '[0-9]+' | awk '{s += $1} END {print s + 0}'; }
pass=$(sum "$PASS_RE"); fail=$(sum "$FAIL_RE")

# Any failure is RED, however few tests ran. Too few results with no failures means
# the run broke (disk full, compile error, cut off): INCOMPLETE, never green.
if [ "$fail" -gt 0 ]; then result=RED
elif grep -q '^CUT-OFF' "$log" || [ "$pass" -lt "$MIN_TESTS" ]; then result=INCOMPLETE
elif [ "$rc" -ne 0 ]; then result=RED
else result=GREEN; fi

printf 'commit=%s\nhost=%s\njob=%s\npass=%s\nfail=%s\nexit=%s\nseconds=%s\nresult=%s\nlog=%s\n' \
  "$commit" "$host" "$job" "$pass" "$fail" "$rc" "$secs" "$result" "$log" > "$summary"
[ "$KEEP_REMOTE" = 1 ] || "${SSH[@]}" "$host" "rm -rf '$rdir'" 2>/dev/null

ended "$result pass=$pass fail=$fail exit=$rc commit=$short secs=$secs"
