#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the protected names to your repo before use.
# push-branch.sh: the one way anything is published. Raw `git push` stays
# gated in Claude Code's settings (templates/claude-settings.json), so a
# mistaken or injected push waits for the owner, while ordinary branches go
# out without a prompt at 3 a.m. Owners and builders commit; only the
# orchestrator runs this (the pre-push hook in docs/03 refuses the others).
#
#   bash scripts/push-branch.sh <worktree> <branch>          push only
#   bash scripts/push-branch.sh <worktree> <branch> \
#        --pr <body.md> --title "<title>" [--base <branch>]  push, then open or update the pull request
#        --review <builder-family> --focus "<question>"      then start the reviews (with or without --pr)
#        [--spec <file>] [--job <name>]                      what reviewers check against (default: the body)
#
# Every push is checked first, and refused when:
#   - the branch is protected, private or on the hold list, or is checked out elsewhere
#   - the work folder has uncommitted changes: what you tested is not what you would push
#   - a new commit has the wrong author or committer
#   - a private word is in a new commit (also one that a later commit removed again), its
#     message, the title, the body or the question (private-words.sh)
# Never a force push. All checks come before the push, so a refusal publishes nothing.
#
# Hold list: $OFFICE/hold-branches.txt, one "<branch> <reason>" per line.
# Reviews are started by on-round-done.sh: two families other than the builder's.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
# shellcheck source=scripts/private-words.sh
. "$HERE/private-words.sh" || exit 1
ALERTS="$OFFICE/alerts.log"
PROTECTED_BRANCH_RE="${PROTECTED_BRANCH_RE:-^(main|master|develop|release/.*)$}"
PRIVATE_BRANCH_RE="${PRIVATE_BRANCH_RE:-^(build/)?(private|sec|security)([/_-]|$)}"   # never pushed to a public remote
HOLD_LIST="${HOLD_LIST:-$OFFICE/hold-branches.txt}"
MAIN_BRANCH="${MAIN_BRANCH:-main}"
COMMIT_AUTHOR_RE="${COMMIT_AUTHOR_RE:-}"   # allowed e-mail addresses; empty = exactly the repo's own user.email
REPO_SLUG="${REPO_SLUG:-}"

wt="${1:-}"; br="${2:-}"
say() { mkdir -p "$OFFICE"; echo "$(date '+%Y-%m-%d %H:%M') ended: PUSH ${br:-?} $*" >> "$ALERTS"; echo "push-branch: $*" >&2; }
refuse() { say "REFUSED ($*)"; exit 1; }
[ -n "$br" ] || refuse "usage: push-branch.sh <worktree> <branch> [--pr <body> --title <title>] [--review <family> --focus <question>]"
shift 2
body=""; title=""; base="$MAIN_BRANCH"; fam=""; focus=""; spec=""; job=""
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || refuse "$1 needs a value"
  case "$1" in
    --pr) body="$2" ;; --title) title="$2" ;; --base) base="$2" ;; --review) fam="$2" ;;
    --focus) focus="$2" ;; --spec) spec="$2" ;; --job) job="$2" ;;
    *) refuse "unknown option $1" ;;
  esac
  shift 2
done

[[ "$br" =~ ^[A-Za-z0-9_][A-Za-z0-9._/-]*$ ]] || refuse "not a plain branch name"
[[ "$base" =~ ^[A-Za-z0-9_][A-Za-z0-9._/-]*$ ]] || refuse "not a plain base branch name"
[[ "$br" =~ $PROTECTED_BRANCH_RE ]] && refuse "protected branch"
[[ "$br" =~ $PRIVATE_BRANCH_RE ]] && refuse "private or security branch: never pushed"
held=$([ -f "$HOLD_LIST" ] && awk -v b="$br" '$1 == b { $1 = ""; print "on hold:" ($0 == "" ? " no reason given" : $0); exit }' "$HOLD_LIST")
[ -z "$held" ] || refuse "$held"
[ "$(git -C "$wt" rev-parse --abbrev-ref HEAD 2>/dev/null)" = "$br" ] || refuse "worktree is not on $br"
dirty=$(git -C "$wt" status --porcelain 2>&1) && [ -z "$dirty" ] || refuse "uncommitted changes in the work folder"

# The two publishing steps need their papers before anything leaves the machine.
if [ -n "$body$title" ]; then
  [ -n "$body" ] && [ -n "$title" ] || refuse "a pull request needs both --pr <body file> and --title"
  [ -s "$body" ] || refuse "body file missing or empty"
  [ -n "$REPO_SLUG" ] || refuse "REPO_SLUG not set in lab.env"
  command -v gh >/dev/null 2>&1 || refuse "gh is not installed"
fi
if [ -n "$fam$focus" ]; then
  [ -n "$fam" ] && [ -n "$focus" ] || refuse "reviews need both --review <builder-family> and --focus <question>"
  spec="${spec:-$body}"
  [ -n "$spec" ] && [ -s "$spec" ] || refuse "reviewers need something to check against: --spec <file> or --pr <body file>"
fi

# What this push would publish: everything on the branch that main does not have.
git -C "$wt" fetch -q origin "$MAIN_BRANCH" 2>/dev/null || refuse "cannot fetch $MAIN_BRANCH from origin"
range="origin/$MAIN_BRANCH..HEAD"
tmp=$(mktemp -d) || refuse "no temporary folder"
trap 'rm -rf "$tmp"' EXIT
git -C "$wt" log --format='%ae%n%ce' "$range" > "$tmp/authors" 2>/dev/null \
  && git -C "$wt" log --format='%B' "$range" > "$tmp/commit messages" \
  && git -C "$wt" log -p --text --no-color --no-ext-diff --no-textconv --format= "$range" > "$tmp/patches" \
  && git -C "$wt" diff --text --no-color --no-ext-diff --no-textconv "origin/$MAIN_BRANCH...HEAD" >> "$tmp/patches" \
  || refuse "cannot read the new commits"   # the diff adds what a merge commit changed by hand
[ -s "$tmp/authors" ] || refuse "nothing new to push: the branch is already on $MAIN_BRANCH"

if [ -n "$COMMIT_AUTHOR_RE" ]; then wrong=$(sort -u "$tmp/authors" | grep -Ev -- "$COMMIT_AUTHOR_RE")
else
  me=$(git -C "$wt" config user.email) || refuse "no user.email in this repo and no COMMIT_AUTHOR_RE in lab.env"
  wrong=$(sort -u "$tmp/authors" | grep -Fvx -- "$me")
fi
[ -z "$wrong" ] || refuse "$(echo "$wrong" | wc -l | tr -d ' ') wrong author or committer address(es) in the new commits"

grep -a '^+' "$tmp/patches" > "$tmp/changed files"   # added lines and new file names; removed lines are fine
printf '%s\n' "$br" "$title" "$focus" > "$tmp/branch name, title or question"
[ -z "$body" ] || cp "$body" "$tmp/body"
[ -z "$spec" ] || cp "$spec" "$tmp/spec"
for part in "commit messages" "changed files" "branch name, title or question" body spec; do
  [ -f "$tmp/$part" ] || continue
  LC_ALL=C grep -aEq -- "$BRIEF_PRIVATE_RE" "$tmp/$part"
  case $? in
    1) ;;   # looked, and found nothing
    0) refuse "private word in: $part" ;;   # name the place, never the word
    *) refuse "the private-word pattern does not work; check BRIEF_PRIVATE_EXTRA" ;;
  esac
done

short=$(git -C "$wt" rev-parse --short HEAD)
ORCHESTRATOR_PUSH=1 git -C "$wt" push -u origin "refs/heads/${br}:refs/heads/${br}" > /dev/null 2>&1 \
  || { say "FAILED (not a fast-forward, or the remote refused; never force)"; exit 1; }
did="head $short"

if [ -n "$body" ]; then
  nr=$(gh pr list -R "$REPO_SLUG" --head "$br" --state open --json number -q '.[0].number // empty' 2>/dev/null) \
    || { say "FAILED ($did is pushed, but the pull requests could not be read; run the same command again)"; exit 1; }
  if [ -n "$nr" ]; then
    gh pr edit "$nr" -R "$REPO_SLUG" --title "$title" --body-file "$body" --base "$base" > /dev/null 2>&1 \
      || { say "FAILED ($did is pushed, but pull request $nr was not updated; run the same command again)"; exit 1; }
  else   # a draft: guard-pr.sh marks it ready when every gate is green
    url=$(gh pr create -R "$REPO_SLUG" --head "$br" --base "$base" --title "$title" --body-file "$body" --draft 2>/dev/null) \
      || { say "FAILED ($did is pushed, but no pull request was opened; run the same command again)"; exit 1; }
    nr="${url##*/}"
  fi
  did="$did, pull request $nr"
fi

if [ -n "$fam" ]; then
  bash "$HERE/launch.sh" on-round-done.sh "$fam" "${job:-${br//\//-}-$short}" "$(cd "$wt" && pwd)" \
    "$(cd "$(dirname "$spec")" && pwd)/$(basename "$spec")" --base "origin/$base" --focus "$focus" > /dev/null \
    || { say "FAILED ($did is published, but the reviews did not start)"; exit 1; }
  did="$did, reviews starting"
fi
say "DONE ($did)"
