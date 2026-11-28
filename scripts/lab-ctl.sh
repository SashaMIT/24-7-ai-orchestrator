#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt to your lab before use.
# lab-ctl.sh: the small, routine actions the orchestrator takes overnight,
# behind one allow-list entry (Bash(bash scripts/lab-ctl.sh:*)), so none of
# them waits for an approval prompt while the owner sleeps. The orchestrator
# runs in ~/office while code lives in worktrees, and "git -C <worktree> ..."
# matches no allow rule, so worktree git goes through here too. Each action is
# narrow on purpose: no push, no force, no deleting work that is not merged.
#
#   bash scripts/lab-ctl.sh pause <family>          stop idle alarms for a lane (quota spent)
#   bash scripts/lab-ctl.sh resume <family>
#   bash scripts/lab-ctl.sh supersede <job>         a queued review for <job> skips itself
#   bash scripts/lab-ctl.sh stop <family>__<job>    stop one of its own jobs (from running/)
#   bash scripts/lab-ctl.sh worktree-remove <path>  remove a CLEAN linked worktree, then prune
#   bash scripts/lab-ctl.sh branch-delete <branch>  delete a MERGED local branch (git branch -d)
#   bash scripts/lab-ctl.sh restore <worktree>      undo edits to tracked files (after a reviewer wrote)
#   bash scripts/lab-ctl.sh probe <ssh-host>        reachable? (ssh, never ping)
#   bash scripts/lab-ctl.sh git <worktree> <status|diff|log|show|rev-parse|cat-file|add|commit|fetch|merge> [args]
#   bash scripts/lab-ctl.sh pr-dequeue <pr>         late High: stop its guard, take it out of the
#                                                   merge queue, turn off auto-merge, back to draft
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
REPO="${REPO:-}"; WORKTREES="${WORKTREES:-$HOME/code/worktrees}"; REPO_SLUG="${REPO_SLUG:-}"
cmd="${1:-}"; arg="${2:-}"
die() { echo "lab-ctl: $*" >&2; exit 1; }
[ -n "$arg" ] || die "usage: lab-ctl.sh <pause|resume|supersede|stop|worktree-remove|branch-delete|restore|probe|git|pr-dequeue> <name> ..."
case "$arg" in *..*|*"*"*) die "refusing a suspicious name: $arg" ;; esac
mkdir -p "$OFFICE/paused" "$OFFICE/superseded"
inside() {   # is $1 a git folder under WORKTREES or the main clone?
  local p; p=$(cd "$1" 2>/dev/null && pwd -P) || return 1
  case "$p/" in "$(cd "$WORKTREES" 2>/dev/null && pwd -P)/"*|"$(cd "$REPO" 2>/dev/null && pwd -P)/"*) [ -e "$p/.git" ] ;; *) return 1 ;; esac
}
stop_pid_file() { [ -e "$1" ] || return 1; read -r pid _ < "$1"; pkill -TERM -P "$pid" 2>/dev/null; kill -TERM "$pid" 2>/dev/null; echo "stopped $(basename "$1" .pid) (pid $pid)"; }

case "$cmd" in
  pause)     touch "$OFFICE/paused/$arg" && echo "paused lane $arg" ;;
  resume)    [ -e "$OFFICE/paused/$arg" ] && mv "$OFFICE/paused/$arg" "$OFFICE/paused/.$arg.resumed"; echo "resumed lane $arg" ;;
  supersede) touch "$OFFICE/superseded/$arg" && echo "marked $arg superseded" ;;
  stop)      stop_pid_file "$OFFICE/running/$arg.pid" || die "no running job $arg" ;;   # its traps clean up the rest
  worktree-remove)
    [ -d "$REPO/.git" ] || die "REPO is not set to a git clone in lab.env"
    [ -f "$arg/.git" ] || die "$arg is not a linked worktree (a main repository is never removed)"
    [ -z "$(git -C "$arg" status --porcelain)" ] || die "$arg has uncommitted work"
    git -C "$REPO" worktree remove "$arg" && git -C "$REPO" worktree prune && echo "removed worktree $arg" ;;
  branch-delete)
    [ -d "$REPO/.git" ] || die "REPO is not set to a git clone in lab.env"
    git -C "$REPO" branch -d "$arg" ;;   # -d refuses a branch that is not merged
  restore)
    inside "$arg" || die "$arg is not a worktree under WORKTREES or REPO"
    git -C "$arg" restore --staged --worktree -- . && echo "restored tracked files in $arg" ;;
  probe)
    if ssh -o BatchMode=yes -o ConnectTimeout=8 "$arg" true 2>/dev/null; then echo "$arg: up"
    else echo "$arg: no ssh answer (check for a new address or sleep before calling it down)"; fi ;;
  git)
    sub="${3:-}"; inside "$arg" || die "$arg is not a worktree under WORKTREES or REPO"
    case "$sub" in
      status|diff|log|show|rev-parse|cat-file|add|commit|fetch|merge) shift 3; git -C "$arg" "$sub" "$@" ;;
      *) die "git '$sub' is not allowed here (no push, reset, rebase or clean; use push-branch.sh to push)" ;;
    esac ;;
  pr-dequeue)
    [ -n "$REPO_SLUG" ] || die "REPO_SLUG not set in lab.env"
    stop_pid_file "$OFFICE/running/guard__pr-$arg.pid" >/dev/null 2>&1 || true   # its watcher first
    id=$(gh pr view "$arg" -R "$REPO_SLUG" --json id -q .id 2>/dev/null) || die "cannot read PR $arg"
    # Out of the merge queue (if queued), auto-merge off, back to draft. Check field names in GitHub's docs.
    gh api graphql -f query='mutation($id:ID!){dequeuePullRequest(input:{id:$id}){clientMutationId}}' -f id="$id" > /dev/null 2>&1
    gh pr merge "$arg" -R "$REPO_SLUG" --disable-auto > /dev/null 2>&1
    gh pr ready "$arg" -R "$REPO_SLUG" --undo > /dev/null 2>&1
    echo "$(date '+%Y-%m-%d %H:%M') ended: GUARD pr-$arg DEQUEUED (late finding; not merged)" >> "$ALERTS"
    echo "pulled PR $arg: dequeued, auto-merge off, draft" ;;
  *) die "unknown command '$cmd'" ;;
esac
