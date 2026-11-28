#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the test command, counts and limits before use.
# receipt-remote.sh: run the FULL test suite for one exact commit on a
# test machine, save a log and a summary, write one "ended: RECEIPT" line.
#
#   receipt-remote.sh <ssh-host> <repo-or-worktree> <commit> <job>
#   TEST_CMD='cargo test --workspace --no-fail-fast' \
#     receipt-remote.sh STUDIO_1_HOST ~/code/worktrees/login HEAD login-r2
#
# The exact commit is sent with "git archive" over ssh, so uncommitted
# edits can never sneak in. Note: the copy has no .git folder, so tests
# that read git history must run on a real checkout instead.
# One suite per machine at a time: this script queues on the host's lock.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
TEST_CMD="${TEST_CMD:-}"        # your FULL-suite command, never a name filter
MIN_TESTS="${MIN_TESTS:-100}"    # fewer results than this = INCOMPLETE, not green
KEEP_REMOTE="${KEEP_REMOTE:-0}"  # 1 = keep the copy on the test machine (disks fill fast)
# Count patterns: the default fits cargo, pytest and jest summaries ("N passed", "N failed").
PASS_RE="${PASS_RE:-[0-9]+ passed}"; FAIL_RE="${FAIL_RE:-[0-9]+ failed}"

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
mkdir -p "$OFFICE/receipts"
log="$OFFICE/receipts/$job-$host-$short.log"; summary="${log%.log}.txt"
rdir="receipts/$job-$short"   # relative to the remote user's home

# Probe with ssh, not ping. A failure may mean a new address or a sleeping machine.
ssh -o BatchMode=yes -o ConnectTimeout=8 "$host" true 2>/dev/null \
  || { ended "REFUSED (ssh failed: check for a moved address or sleep before calling it down)"; exit 1; }

git -C "$repo" archive --format=tar "$commit" \
  | ssh "$host" "rm -rf '$rdir' && mkdir -p '$rdir' && tar -xf - -C '$rdir'" \
  || { ended "REFUSED (copy to host failed; disk full?)"; exit 1; }

echo "commit=$commit host=$host job=$job started=$(date '+%F %T') cmd=$TEST_CMD" > "$log"
start=$(date +%s)
# Unquoted heredoc on purpose: $rdir and $TEST_CMD are filled in on this machine.
# shellcheck disable=SC2087
ssh "$host" bash -l -s >> "$log" 2>&1 <<EOF
set -o pipefail
ulimit -n 10240 2>/dev/null || true   # macOS ssh sessions start with a low open-files limit
cd "$rdir" || exit 97
$TEST_CMD
EOF
rc=$?
secs=$(( $(date +%s) - start ))

sum() { grep -Eo "$1" "$log" | grep -Eo '[0-9]+' | awk '{s += $1} END {print s + 0}'; }
pass=$(sum "$PASS_RE"); fail=$(sum "$FAIL_RE")

# Too few results means the run broke (disk full, compile error, cut off), not a pass.
if [ "$pass" -lt "$MIN_TESTS" ]; then result=INCOMPLETE
elif [ "$rc" -eq 0 ] && [ "$fail" -eq 0 ]; then result=GREEN
else result=RED; fi

printf 'commit=%s\nhost=%s\njob=%s\npass=%s\nfail=%s\nexit=%s\nseconds=%s\nresult=%s\nlog=%s\n' \
  "$commit" "$host" "$job" "$pass" "$fail" "$rc" "$secs" "$result" "$log" > "$summary"
[ "$KEEP_REMOTE" = 1 ] || ssh "$host" "rm -rf '$rdir'" 2>/dev/null

ended "$result pass=$pass fail=$fail exit=$rc commit=$short secs=$secs"
