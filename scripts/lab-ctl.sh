#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt to your lab before use.
# lab-ctl.sh: the small, routine writes the orchestrator makes overnight,
# behind one allow-list entry (Bash(bash scripts/lab-ctl.sh:*)), so none of
# them waits for an approval prompt while the owner sleeps. Each one is
# narrow on purpose: no force, no deleting work that is not merged.
#
#   bash scripts/lab-ctl.sh pause <family>        stop idle alarms for a lane (quota spent)
#   bash scripts/lab-ctl.sh resume <family>
#   bash scripts/lab-ctl.sh supersede <job>       a queued review for <job> skips itself
#   bash scripts/lab-ctl.sh stop <family>__<job>  stop one of its own jobs (from running/)
#   bash scripts/lab-ctl.sh worktree-remove <path> remove a CLEAN linked worktree, then prune
#   bash scripts/lab-ctl.sh branch-delete <branch> delete a MERGED local branch (git branch -d)
#   bash scripts/lab-ctl.sh restore <worktree>    undo edits to tracked files (after a reviewer wrote)
#   bash scripts/lab-ctl.sh probe <ssh-host>      reachable? (ssh, never ping)
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
REPO="${REPO:-}"
cmd="${1:-}"; arg="${2:-}"
die() { echo "lab-ctl: $*" >&2; exit 1; }
[ -n "$arg" ] || die "usage: lab-ctl.sh <pause|resume|supersede|stop|worktree-remove|branch-delete|restore|probe> <name>"
case "$arg" in *..*|*"*"*) die "refusing a suspicious name: $arg" ;; esac
mkdir -p "$OFFICE/paused" "$OFFICE/superseded"

case "$cmd" in
  pause)     touch "$OFFICE/paused/$arg" && echo "paused lane $arg" ;;
  resume)    [ -e "$OFFICE/paused/$arg" ] && mv "$OFFICE/paused/$arg" "$OFFICE/paused/.$arg.resumed"; echo "resumed lane $arg" ;;
  supersede) touch "$OFFICE/superseded/$arg" && echo "marked $arg superseded" ;;
  stop)
    f="$OFFICE/running/$arg.pid"; [ -e "$f" ] || die "no running job $arg"
    read -r pid _ < "$f"
    pkill -TERM -P "$pid" 2>/dev/null; kill -TERM "$pid" 2>/dev/null   # its traps clean up the rest
    echo "stopped $arg (pid $pid)" ;;
  worktree-remove)
    [ -d "$REPO/.git" ] || die "REPO is not set to a git clone in lab.env"
    [ -f "$arg/.git" ] || die "$arg is not a linked worktree (a main repository is never removed)"
    [ -z "$(git -C "$arg" status --porcelain)" ] || die "$arg has uncommitted work"
    git -C "$REPO" worktree remove "$arg" && git -C "$REPO" worktree prune && echo "removed worktree $arg" ;;
  branch-delete)
    [ -d "$REPO/.git" ] || die "REPO is not set to a git clone in lab.env"
    git -C "$REPO" branch -d "$arg" ;;   # -d refuses a branch that is not merged
  restore)
    [ -e "$arg/.git" ] || die "$arg is not a git worktree"
    git -C "$arg" restore --staged --worktree -- . && echo "restored tracked files in $arg" ;;
  probe)
    if ssh -o BatchMode=yes -o ConnectTimeout=8 "$arg" true 2>/dev/null; then echo "$arg: up"
    else echo "$arg: no ssh answer (check for a new address or sleep before calling it down)"; fi ;;
  *) die "unknown command '$cmd'" ;;
esac
