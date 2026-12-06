#!/usr/bin/env bash
# =====================================================================
# prepush-check.sh: the orchestrator's own hand changes get the reviewer's
# read BEFORE they are pushed, the same as any builder's work gets a plan first.
#
#   bash scripts/prepush-check.sh <name> <worktree> "<why this change>" [<family>:<kind>]
#   bash scripts/prepush-check.sh fix-merge ~/code/worktrees/sync "restore two hunks a merge dropped"
#
# It writes a brief holding the reason and the change (the uncommitted diff, or the
# newest commit if the tree is clean), then sends it to one reviewer through
# run-review.sh. Push only after that review ends with VERDICT: PASS, or after every
# finding is answered in writing.
# Settings come from $OFFICE/lab.env; REVIEWER sets the default <family>:<kind>.
# =====================================================================
set -uo pipefail
OFFICE="${OFFICE:-$HOME/office}"; [ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
HERE="$(cd "$(dirname "$0")" && pwd)"

name="${1:-}"; wt="${2:-}"; why="${3:-}"; reviewer="${4:-${REVIEWER:-}}"
[ -n "$name" ] && [ -d "$wt" ] && [ -n "$why" ] || { echo "usage: prepush-check.sh <name> <worktree> \"<why>\" [<family>:<kind>]" >&2; exit 2; }
[ -n "$reviewer" ] || { echo "prepush-check: no reviewer (pass <family>:<kind> or set REVIEWER in lab.env)" >&2; exit 2; }

mkdir -p "$OFFICE/briefs"; brief="$OFFICE/briefs/prepush-$name.md"
{
  echo "# A hand change to check before it is pushed: $name"
  echo
  echo "Why: $why"
  echo
  echo "Check that the change does what it says, breaks nothing else, and weakens no test or check."
  echo "For a merge or conflict resolution, confirm that every hunk from both sides survived."
  echo "List findings with severities, then end with one line: VERDICT: PASS, or VERDICT: HOLD (reasons)."
  echo
  echo '```diff'
  if [ -n "$(git -C "$wt" status --porcelain --untracked-files=no)" ]; then
    git -C "$wt" diff HEAD
  else
    git -C "$wt" show --format='%s%n%n%b' HEAD
  fi
  echo '```'
} > "$brief"

exec bash "$HERE/run-review.sh" "$reviewer" "prepush-$name" "$brief" --cwd "$wt"
