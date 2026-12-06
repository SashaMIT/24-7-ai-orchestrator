#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the builder commands, paths and limits before use.
# CLI flags change between versions: check each tool's --help.
# run-build.sh: start one builder on one spec, in its own git worktree,
# and write exactly one "ended: BUILD ..." line to the alert log.
#
#   bash scripts/run-build.sh <family>[:<kind>] <job> <spec.md> [base-ref]
#   bash scripts/run-build.sh cursor             login-r1 ~/office/specs/login-r1.md origin/main
#   bash scripts/run-build.sh cursor             login-r2 ~/office/specs/login-r2.md   # fix round
#   bash scripts/run-build.sh deepseek:local-omp login-r3 ~/office/specs/login-r3.md   # local model
#
# The FAMILY (cursor, codex, deepseek, glm, ...) is the AI family: it names the pid file and
# is what the cross-family review rule compares. The KIND says how to run it: cursor
# (Grok via Cursor's agent CLI), codex (Codex CLI), claude (a separate Claude Code run in
# the worktree, for a one-Mac Tier 1), local-omp (oh-my-pi driving a local
# model: $OMP_MODEL as provider/model, provider set to your local endpoint per omp's docs;
# $OMP_HOST is the lock name). Without ":kind", the kind is the family name.
# Settings (REPO, OMP_MODEL, ...) come from $OFFICE/lab.env, so calls need no VAR= prefixes.
# The builder writes its report to .build-report.md in the worktree (git-ignored here) and
# prints BUILD: DONE or BUILD: BLOCKED (reason) as its last line; the report is moved to
# $OFFICE/logs/report-<job>.md before the clean-worktree check. Two endings still go on to the
# checks when the builder left committed work: no BUILD line at all, and a BLOCKED whose
# reason is only its own sandbox (SANDBOX_BLOCK_RE). The checks, not the builder, decide.
# The worktree is the job name minus a trailing -rN, so fix rounds reuse it.
# The builder pre-flight checklist is appended to every spec, because a builder
# inside its worktree cannot read the office folder. A pre-push hook (docs/03)
# stops any push.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
REPO="${REPO:-}"                     # your local clone, for example ~/code/YOUR_REPO
WORKTREES="${WORKTREES:-$HOME/code/worktrees}"
CAP_HOURS="${CAP_HOURS:-6}"          # wall-clock limit for one build
AUTO_ROUND="${AUTO_ROUND:-1}"        # 1 = run on-round-done.sh after a clean DONE
PREFLIGHT="${PREFLIGHT:-$OFFICE/templates/builder-preflight.md}"
PRE_LOCAL_CMD="${PRE_LOCAL_CMD:-}"   # must pass before a local model job starts (heat, clock cap: docs/16)
PROMPT="${PROMPT:-$OFFICE/templates/review-prompt.md}"   # what on-round-done.sh builds the review brief from
# A BLOCKED reason that only says the builder's sandbox stopped it (not the code):
SANDBOX_BLOCK_RE="${SANDBOX_BLOCK_RE:-sandbox|operation not permitted|cannot bind|toolchain|full suite.*(timed out|timeout)}"

slot="${1:-}"; job="${2:-}"; spec="${3:-}"
fam="${slot%%:*}"; kind="${slot#*:}"
ended() { echo "$(date '+%Y-%m-%d %H:%M') ended: BUILD ${job:-?} ${fam:-?} $*" >> "$ALERTS"; }
[ -n "$spec" ] || { ended "REFUSED (usage: run-build.sh <family>[:<kind>] <job> <spec> [base-ref])"; exit 1; }
# The design pre-flight is part of the one path every build takes, not a step to remember:
# a spec that has not been through scripts/design-preflight.sh is refused. SKIP_DESIGN=1 only
# for a tiny mechanical fix (formatting, one lint line) the orchestrator has already checked.
if [ "${SKIP_DESIGN:-0}" != 1 ] && ! grep -q '^## DESIGN PRE-FLIGHT' "$spec"; then
  ended "REFUSED (no design pre-flight in the spec: run scripts/design-preflight.sh first)"; exit 1
fi
base_given=0; [ -n "${4:-}" ] && base_given=1; base="${4:-origin/main}"
if [[ "$job" =~ ^(.+)-r[0-9]+$ ]]; then wt="$WORKTREES/${BASH_REMATCH[1]}"; else wt="$WORKTREES/$job"; fi
log="$OFFICE/logs/build-$job.log"
report="$OFFICE/logs/report-$job.md"   # the builder writes .build-report.md; it is moved here
pidf="$OFFICE/running/${fam}__${job}.pid"
mkdir -p "$OFFICE/logs" "$OFFICE/running" "$WORKTREES"

# A local model takes one job per machine: re-run under that machine's lock.
if [ "$kind" = local-omp ] && [ -z "${HOLDING_BUILD_LOCK:-}" ]; then
  export HOLDING_BUILD_LOCK=1; exec bash "$HERE/queue-lock.sh" "${OMP_HOST:-omp}" bash "$0" "$@"
fi

# Refuse loudly: every outcome, including a refusal, writes an ended line.
[ -d "$REPO/.git" ] || { ended "REFUSED (REPO is not set to a git clone)"; exit 1; }
[ -s "$spec" ] || { ended "REFUSED (spec missing or empty)"; exit 1; }
[ -s "$PREFLIGHT" ] || { ended "REFUSED (pre-flight missing: copy templates/ into $OFFICE/templates)"; exit 1; }
# Check what the reviews will need BEFORE the build spends hours. A missing review input used
# to show up only after the build and push, when every review refused.
if [ "$AUTO_ROUND" = 1 ]; then
  [ -s "$PROMPT" ] || { ended "REFUSED (review prompt missing at $PROMPT: the reviews after this build would refuse)"; exit 1; }
  [ -n "${CHECK_CMD:-}" ] || { ended "REFUSED (CHECK_CMD not set: the round could not be checked after this build)"; exit 1; }
fi
if [ -d "$wt" ]; then
  [ -z "$(git -C "$wt" status --porcelain)" ] || { ended "REFUSED (worktree not clean; commit or move changes first)"; exit 1; }
else
  git -C "$REPO" fetch -q origin 2>/dev/null || true
  git -C "$REPO" worktree prune      # forget worktrees that were moved aside
  br="build/$(basename "$wt")"
  if git -C "$REPO" show-ref -q --verify "refs/heads/$br"; then
    # Reusing an existing build branch: an explicit base-ref that disagrees is a mistake, not a hint.
    if [ "$base_given" = 1 ] && [ "$(git -C "$REPO" rev-parse "$br")" != "$(git -C "$REPO" rev-parse "$base" 2>/dev/null)" ]; then
      ended "REFUSED (branch $br exists at another commit than $base; drop the base-ref to reuse it, or rename the branch)"; exit 1
    fi
    add=("$wt" "$br")
  else add=(-b "$br" "$wt" "$base"); fi
  git -C "$REPO" worktree add -q "${add[@]}" || { ended "REFUSED (git worktree add failed)"; exit 1; }
  # Remember what this branch is stacked on, so its reviews diff against that, not main.
  git -C "$REPO" config "branch.$br.labBase" "$base"
fi
start_head=$(git -C "$wt" rev-parse HEAD)
# The builder's report file stays out of git: ignore it in this repository only.
excl="$(git -C "$wt" rev-parse --git-path info/exclude)"; case "$excl" in /*) ;; *) excl="$wt/$excl" ;; esac
mkdir -p "$(dirname "$excl")"; grep -qx '.build-report.md' "$excl" 2>/dev/null || echo '.build-report.md' >> "$excl"
prompt="$(cat "$spec"; printf '\n\n'; cat "$PREFLIGHT")"

case "$kind" in
  codex)  # --add-dir lets the sandbox write the shared .git of a linked worktree, so Codex can commit
    gitdir=$(cd "$wt" && cd "$(git rev-parse --git-common-dir)" && pwd)
    cmd=(codex exec -m "${CODEX_MODEL:-gpt-6-astra}" -c model_reasoning_effort=xhigh \
         --sandbox workspace-write --add-dir "$gitdir" -C "$wt" "$prompt") ;;
  cursor) cmd=(cursor-agent -p --model "${CURSOR_MODEL:-grok-4.7-xhigh}" --output-format text "$prompt") ;;
  # Claude as a worker (Tier 1: one Mac, Claude plus one other CLI). Edits are accepted
  # inside the worktree only; check `claude --help` for the permission flags in your version.
  claude) cmd=(env -u CLAUDECODE claude -p --permission-mode acceptEdits "$prompt") ;;   # a separate run, not a nested session
  local-omp)
    if [ -n "$PRE_LOCAL_CMD" ] && ! bash -c "$PRE_LOCAL_CMD" > /dev/null 2>&1; then
      ended "REFUSED (pre-check failed: $PRE_LOCAL_CMD)"; exit 1
    fi
    [ -n "${OMP_MODEL:-}" ] || { ended "REFUSED (OMP_MODEL not set in lab.env)"; exit 1; }
    cmd=(omp -p --no-session --cwd "$wt" --model "$OMP_MODEL" "$prompt") ;;
  *)      ended "REFUSED (no build command for '$kind'; Gemini is a reviewer only here; add a case to run-build.sh)"; exit 1 ;;
esac

wip() {   # staged, unstaged and untracked work, so nothing is lost if the builder dies
  ( cd "$wt" && git diff --binary HEAD
    git ls-files -o --exclude-standard | while IFS= read -r f; do git diff --binary --no-index /dev/null "$f"; done
  ) > "$OFFICE/logs/wip-$job.patch" 2>/dev/null
}
set -m    # each background job gets its own process group, so a kill reaches its children
( cd "$wt" && exec "${cmd[@]}" ) > "$log" 2>&1 < /dev/null &
pid=$!
( for _ in $(seq 1 $((CAP_HOURS * 4))); do sleep 900; wip; done; kill -TERM -- -"$pid" 2>/dev/null ) &
watcher=$!
set +m
echo "$$ $log" > "$pidf"
cleanup() { kill -TERM -- -"$pid" 2>/dev/null; kill -TERM -- -"$watcher" 2>/dev/null; rm -f "$pidf"; }
trap cleanup EXIT INT TERM

wait "$pid"; rc=$?
kill -TERM -- -"$watcher" 2>/dev/null; kill -TERM -- -"$pid" 2>/dev/null   # leftover children too
wip

# Move the builder's report out of the worktree first, so it never counts as uncommitted work.
[ -f "$wt/.build-report.md" ] && mv -f "$wt/.build-report.md" "$report"
commits=$(git -C "$wt" rev-list --count "$start_head"..HEAD)
dirty=$(git -C "$wt" status --porcelain | wc -l | tr -d ' ')
# The builder's own final line (stdout) decides, anchored, never a loose word; the
# report's last line is the fallback if the CLI swallowed stdout.
last=$(grep -E '^BUILD: (DONE|BLOCKED)' "$log" | tail -1)
[ -n "$last" ] || last=$(grep -E '^BUILD: (DONE|BLOCKED)' "$report" 2>/dev/null | tail -1)
case "$last" in
  "BUILD: DONE"*)    res=DONE ;;
  "BUILD: BLOCKED"*) res="BLOCKED${last#BUILD: BLOCKED}" ;;
  *)                 res=NO-REPORT ;;
esac
[ "$rc" -eq 143 ] && res="TIMED-OUT (${CAP_HOURS}h cap)"
# Not every missing DONE is a real stop. Builders sometimes finish and never print the line,
# and a sandboxed builder reports BLOCKED when it merely could not bind a socket, run the whole
# suite or reach a toolchain. With committed work, the compile check, the reviews and the
# full-suite receipts decide such a round, exactly as they would decide a DONE.
go=0; [ "$res" = DONE ] && go=1
if [ "$commits" -gt 0 ] && { [ "$res" = NO-REPORT ] || { [[ "$res" == BLOCKED* ]] && grep -Eiq -- "$SANDBOX_BLOCK_RE" <<< "$last"; }; }; then
  go=1; res="$res (work committed: the checks decide)"
fi

# Removed lines get a human look: one builder deleted code it should not have touched.
removed=$(git -C "$wt" diff --numstat "$start_head" HEAD | awk '{s += $2} END {print s + 0}')
ended "$res commits=$commits uncommitted=$dirty removed=$removed exit=$rc head=$(git -C "$wt" rev-parse --short HEAD)"

# Chain the next gate only for clean, committed work that may go on (go=1 above). Work left
# uncommitted (a sandbox that still could not commit) waits for the orchestrator: it runs the
# checks the sandbox blocked, commits, then runs on-round-done.sh itself.
if [ "$go" = 1 ] && [ "$dirty" = 0 ] && [ "$commits" -gt 0 ] && [ "$AUTO_ROUND" = 1 ]; then
  trap - EXIT; cleanup
  bash "$HERE/on-round-done.sh" "$fam" "$job" "$wt" "$spec" --base "$(git -C "$wt" config "branch.$(git -C "$wt" rev-parse --abbrev-ref HEAD).labBase" || echo "$base")"
fi
