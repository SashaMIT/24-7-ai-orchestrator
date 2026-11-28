#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the protected names to your repo before use.
# push-branch.sh: the one way the orchestrator pushes. Raw `git push`
# stays gated in Claude Code's settings (templates/claude-settings.json),
# so a mistaken or injected push waits for the owner, while ordinary
# pull-request branches go out without a prompt at 3 a.m.
#
#   bash scripts/push-branch.sh <worktree> <branch>
#
# Refuses: the main branch, force pushes, branches whose names mark
# private or security work, and anything that is not a plain branch name.
# Workers never run this; the pre-push hook (docs/03) refuses them anyway.
# =====================================================================
set -euo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ALERTS="$OFFICE/alerts.log"
PROTECTED_BRANCH_RE="${PROTECTED_BRANCH_RE:-^(main|master|develop|release/.*)$}"
PRIVATE_BRANCH_RE="${PRIVATE_BRANCH_RE:-^(build/)?(private|sec|security)([/_-]|$)}"   # never pushed to a public remote

wt="${1:-}"; br="${2:-}"
say() { echo "$(date '+%Y-%m-%d %H:%M') ended: PUSH ${br:-?} $*" >> "$ALERTS"; }
[ -n "$br" ] || { say "REFUSED (usage: push-branch.sh <worktree> <branch>)"; exit 1; }

[[ "$br" =~ ^[A-Za-z0-9._/-]+$ ]] || { say "REFUSED (not a plain branch name)"; exit 1; }
[[ "$br" =~ $PROTECTED_BRANCH_RE ]] && { say "REFUSED (protected branch)"; exit 1; }
[[ "$br" =~ $PRIVATE_BRANCH_RE ]] && { say "REFUSED (private or security branch: never pushed)"; exit 1; }
[ "$(git -C "$wt" rev-parse --abbrev-ref HEAD)" = "$br" ] || { say "REFUSED (worktree is not on $br)"; exit 1; }

if ORCHESTRATOR_PUSH=1 git -C "$wt" push -u origin "refs/heads/${br}:refs/heads/${br}" > /dev/null 2>&1; then
  say "DONE (head $(git -C "$wt" rev-parse --short HEAD))"
else
  say "FAILED (not a fast-forward, or the remote refused; never force)"; exit 1
fi
