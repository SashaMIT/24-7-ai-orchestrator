#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt the reviewer family/kind to your lab before use.
# design-preflight.sh: before a build, ask a strong reviewer from a different
# family than the builder for the best implementation of a spec, then write
# a ready-to-build spec that carries the answer.
#
#   bash scripts/design-preflight.sh <family>:<kind> <job> <spec.md> <worktree>
#   bash scripts/design-preflight.sh gemini:gemini-strong login-r1 specs/login-r1.md ~/code/worktrees/login
#   bash scripts/run-build.sh deepseek:local-omp login-r1 specs/login-r1.designed.md
#
# Output: <spec>.designed.md = the spec + "DESIGN PRE-FLIGHT" (the reviewer's answer).
# If the verdict is HOLD, no designed spec is written: fix the spec first.
# Why: catching design faults before code is written avoids whole build/review rounds.
# Cost: one reviewer call per build; worth it whenever a fix round costs more than that.
# When: only for builds that change core or security code. Our measurement found no first-review
#   gain on routine rounds (42% vs 41%), so a job marked KIND=refresh|test|examples|docs skips it.
# =====================================================================
set -euo pipefail
OFFICE="${OFFICE:-$HOME/office}"; [ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
[ $# -eq 4 ] || { echo "usage: $0 <family>:<kind> <job> <spec.md> <worktree>" >&2; exit 2; }
case "${KIND:-core}" in refresh|test|examples|docs) echo "design pre-flight skipped: KIND=$KIND (not core code)"; cp "$3" "${3%.md}.designed.md"; exit 0;; esac
who=$1 job=$2 spec=$3 wt=$4; fam=${who%%:*}
brief="$OFFICE/briefs/preflight-$job.md"; mkdir -p "$OFFICE/briefs"
{ cat "$OFFICE/templates/design-preflight.md"; printf '\n---\nTASK:\n\n'; cat "$spec"; } > "$brief"
bash "$(dirname "$0")/run-review.sh" "$who" "preflight-$job" "$brief" --cwd "$wt"
out="$OFFICE/reviews/$fam-preflight-$job.txt"
grep -q 'VERDICT: PASS' "$out" || { echo "design pre-flight did not pass: fix the spec first ($out)" >&2; exit 1; }
designed="${spec%.md}.designed.md"
{ cat "$spec"; printf '\n\n## DESIGN PRE-FLIGHT (from %s; follow it, and say where you depart and why)\n\n' "$fam"; cat "$out"; } > "$designed"
echo "ready to build: $designed"
