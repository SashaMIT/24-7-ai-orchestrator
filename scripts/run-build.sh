#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the builder commands, paths and limits before use.
# CLI flags change between versions: check each tool's --help.
# run-build.sh: start one builder on one spec, in its own git worktree,
# and write exactly one "ended: BUILD ..." line to the alert log.
#
#   run-build.sh <family> <job> <spec.md> [base-ref]
#   run-build.sh cursor login-r1 ~/office/specs/login-r1.md origin/main
#   run-build.sh cursor login-r2 ~/office/specs/login-r2.md   # fix round, same worktree
#
# The worktree is named after the job without its -rN suffix, so fix
# rounds reuse it. Builders commit locally only. A pre-push hook (see
# docs/03-setup.md) stops any push. Sandboxed builders that cannot
# commit leave changes uncommitted: the orchestrator commits for them.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="${REPO:-}"                     # your local clone, for example ~/code/YOUR_REPO
WORKTREES="${WORKTREES:-$HOME/code/worktrees}"
CAP_HOURS="${CAP_HOURS:-6}"          # wall-clock limit for one build
AUTO_ROUND="${AUTO_ROUND:-1}"        # 1 = run on-round-done.sh after a clean DONE

fam="${1:?family}"; job="${2:?job name}"; spec="${3:?spec file}"; base="${4:-origin/main}"
wt="$WORKTREES/${job%-r[0-9]*}"
log="$OFFICE/logs/build-$job.log"
pidf="$OFFICE/running/${fam}__${job}.pid"
ended() { echo "$(date '+%Y-%m-%d %H:%M') ended: BUILD $job $fam $*" >> "$ALERTS"; }
mkdir -p "$OFFICE/logs" "$OFFICE/running" "$WORKTREES"

# Refuse loudly: every outcome, including a refusal, writes an ended line.
[ -d "$REPO/.git" ] || { ended "REFUSED (REPO is not set to a git clone)"; exit 1; }
[ -s "$spec" ] || { ended "REFUSED (spec missing or empty)"; exit 1; }
if [ -d "$wt" ]; then
  [ -z "$(git -C "$wt" status --porcelain)" ] || { ended "REFUSED (worktree not clean; commit or move changes first)"; exit 1; }
else
  git -C "$REPO" fetch -q origin || true
  git -C "$REPO" worktree add -q -b "build/$(basename "$wt")" "$wt" "$base" \
    || { ended "REFUSED (git worktree add failed)"; exit 1; }
fi
start_head=$(git -C "$wt" rev-parse HEAD)
prompt="$(cat "$spec")"   # pass the spec as a file's text, never built by sed into a string

case "$fam" in
  codex)  cmd=(codex exec -m "${CODEX_MODEL:-gpt-6-astra}" -c model_reasoning_effort=xhigh \
            --sandbox workspace-write -C "$wt" "$prompt") ;;
  cursor) cmd=(cursor-agent -p --model "${CURSOR_MODEL:-grok-4.7-xhigh}" --output-format text "$prompt") ;;
  # A local model (DeepSeek, GLM) fills this slot through an agent tool that accepts an
  # OpenAI-compatible base URL: add a case here with that tool's command.
  *)      ended "REFUSED (unknown family '$fam'; add it to run-build.sh)"; exit 1 ;;
esac

echo "$$ $log" > "$pidf"
trap 'rm -f "$pidf"' EXIT
( cd "$wt" && exec "${cmd[@]}" ) > "$log" 2>&1 < /dev/null &
pid=$!

# Watcher: save a patch of uncommitted work every 15 min, stop the build at the cap.
( for _ in $(seq 1 $((CAP_HOURS * 4))); do
    sleep 900; git -C "$wt" diff > "$OFFICE/logs/wip-$job.patch" 2>/dev/null
  done; kill "$pid" 2>/dev/null ) &
watcher=$!

wait "$pid"; rc=$?
pkill -P "$watcher" 2>/dev/null; kill "$watcher" 2>/dev/null

commits=$(git -C "$wt" rev-list --count "$start_head"..HEAD)
dirty=$(git -C "$wt" status --porcelain | wc -l | tr -d ' ')
# Match the builder's own report line, anchored, never a loose word in the log.
last=$(grep -E '^BUILD: (DONE|BLOCKED)' "$log" | tail -1)
case "$last" in
  "BUILD: DONE"*)    res=DONE ;;
  "BUILD: BLOCKED"*) res="BLOCKED${last#BUILD: BLOCKED}" ;;
  *)                 res=NO-REPORT ;;
esac
[ "$rc" -eq 143 ] && res="TIMED-OUT (${CAP_HOURS}h cap)"

# Removed lines get a human look: one builder deleted code it should not have touched.
removed=$(git -C "$wt" diff --numstat "$start_head" HEAD | awk '{s += $2} END {print s + 0}')
ended "$res commits=$commits uncommitted=$dirty removed=$removed exit=$rc head=$(git -C "$wt" rev-parse --short HEAD)"

# Chain the next gate only for a clean, committed DONE.
if [ "$res" = DONE ] && [ "$dirty" = 0 ] && [ "$commits" -gt 0 ] && [ "$AUTO_ROUND" = 1 ]; then
  rm -f "$pidf"
  bash "$HERE/on-round-done.sh" "$fam" "$job" "$wt"
fi
