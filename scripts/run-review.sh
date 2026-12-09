#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt reviewer commands, models and endpoints before use.
# CLI flags change between versions: check each tool's --help.
# run-review.sh: send one brief to one reviewer and write exactly one
# "ended: VERDICT ..." line to the alert log (PASS, HOLD, REFUSED, ...).
#
#   bash scripts/run-review.sh <family>:<kind> <job> <brief.md> [--cwd <worktree>]
#   bash scripts/run-review.sh gemini:gemini-fast    login-r2 briefs/login-r2.md --cwd ~/code/worktrees/login
#   bash scripts/run-review.sh deepseek:local-SPARKS login-r2 briefs/login-r2.md
#   bash scripts/run-review.sh deepseek:local-omp    login-r2 briefs/login-r2.md --cwd ~/code/worktrees/login
#   bash scripts/run-review.sh gemini:gemini-strong  M1-2 briefs/grade-M1-2.md --grade   # booking grader
#
# --grade runs the separate booking grader (templates/grader-prompt.md): the brief must
# ask for a GRADE line, and the ended line is "ended: GRADE <check> <family> BOOK" or
# "DO-NOT-BOOK (...)". The grader must not be a family that built or reviewed the work.
#
# Every reviewer runs inside the worktree under review (--cwd, or REVIEW_CWD from
# on-round-done.sh), so it can read the callers of what changed; with neither, inside a
# fresh empty folder. Never inside the office folder, which holds private notes.
# Settings come from $OFFICE/lab.env (see templates/lab.env).
#
# Kinds:
#   gemini-fast / gemini-strong  Gemini via the Antigravity CLI ($GEMINI_FAST_MODEL /
#                                $GEMINI_STRONG_MODEL, the strong one for the hardest reviews).
#                                Gemini is a reviewer only in these templates.
#   codex                        Codex CLI, read-only sandbox, one reasoning step below builds
#   claude                       a separate Claude Code run in plan (read-only) mode: lets a
#                                Tier 1 lab with one other CLI still have a second family
#   local-<NAME>                 plain chat call to an OpenAI-compatible endpoint:
#                                <NAME>_URL, <NAME>_MODEL, <NAME>_KEY (API key, read at run
#                                time, never in a brief), <NAME>_HOST (lock name). Needs jq.
#   local-omp                    an agent review with oh-my-pi (omp) on a local model:
#                                $OMP_MODEL (provider/model), $OMP_HOST (lock name)
# Local kinds queue on ONE lock per machine, the same name receipt-remote.sh uses.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
REVIEW_MAX_MIN="${REVIEW_MAX_MIN:-90}"        # time limit for a local endpoint answer
ARGV_MAX_KB="${ARGV_MAX_KB:-100}"             # bigger briefs go on standard input, never argv
GEMINI_FAST_MODEL="${GEMINI_FAST_MODEL:-gemini-4-neon-high}"
GEMINI_STRONG_MODEL="${GEMINI_STRONG_MODEL:-gemini-4-carbon-high}"
CODEX_MODEL="${CODEX_MODEL:-gpt-6-astra}"
CODEX_REVIEW_EFFORT="${CODEX_REVIEW_EFFORT:-high}"   # builders run xhigh; reviews one step lower
PRE_LOCAL_CMD="${PRE_LOCAL_CMD:-}"   # must pass before a local model job starts (heat, clock cap: docs/16)
# Things that must never reach a cloud reviewer: home paths, private keys, common token
# shapes. Case-sensitive on purpose. Add your own internal names with BRIEF_PRIVATE_EXTRA.
BRIEF_PRIVATE_RE="${BRIEF_PRIVATE_RE:-$HOME/|-----BEGIN [A-Z ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9_-]{20,}}"
[ -n "${BRIEF_PRIVATE_EXTRA:-}" ] && BRIEF_PRIVATE_RE="$BRIEF_PRIVATE_RE|$BRIEF_PRIVATE_EXTRA"

slot="${1:-}"; job="${2:-}"; brief="${3:-}"
fam="${slot%%:*}"; kind="${slot#*:}"
grade=0; word=VERDICT
for ((i = 4; i <= $#; i++)); do
  case "${!i}" in
    --grade) grade=1; word=GRADE ;;
    --cwd)   j=$((i + 1)); REVIEW_CWD="${!j:-}"; i=$j ;;
  esac
done
ended() { echo "$(date '+%Y-%m-%d %H:%M') ended: $word ${job:-?} ${fam:-?} $*" >> "$ALERTS"; }
[ -n "$brief" ] || { ended "REFUSED (usage: run-review.sh <family>:<kind> <job> <brief> [--cwd dir] [--grade])"; exit 1; }
case "$brief" in /*) ;; *) brief="$(cd "$(dirname "$brief")" 2>/dev/null && pwd)/$(basename "$brief")" ;; esac
out="$OFFICE/reviews/$fam-$job.txt"
mkdir -p "$OFFICE/reviews" "$OFFICE/running" "$OFFICE/superseded"
need() { [ -n "${!1:-}" ] || { ended "REFUSED ($1 not set in lab.env)"; exit 1; }; }

# Local kinds: the pre-check (heat, clock cap) must pass, then re-run under the machine's lock.
if [[ "$kind" == local-* ]] && [ -n "$PRE_LOCAL_CMD" ] && ! bash -c "$PRE_LOCAL_CMD" > /dev/null 2>&1; then
  ended "REFUSED (pre-check failed: $PRE_LOCAL_CMD)"; exit 1
fi
if [[ "$kind" == local-* ]] && [ -z "${HOLDING_REVIEW_LOCK:-}" ]; then
  if [ "$kind" = local-omp ]; then lock="${OMP_HOST:-omp}"; else h="${kind#local-}_HOST"; lock="${!h:-${kind#local-}}"; fi
  export HOLDING_REVIEW_LOCK=1
  exec bash "$HERE/queue-lock.sh" "$lock" bash "$0" "$@"
fi

# A newer round replaced this one while it waited: skip it (bash scripts/lab-ctl.sh supersede <job>).
[ -e "$OFFICE/superseded/$job" ] && { ended "SKIPPED (superseded)"; exit 0; }
[ -s "$brief" ] || { ended "REFUSED (brief missing or empty)"; exit 1; }
grep -q "$word:" "$brief" || { ended "REFUSED (brief has no $word instruction)"; exit 1; }
if [[ "$kind" != local-* ]] && grep -Eq -- "$BRIEF_PRIVATE_RE" "$brief"; then
  ended "REFUSED (brief contains a private pattern; scrub it before a cloud review)"; exit 1
fi

pidf="$OFFICE/running/${fam}__${job}.pid"
tmpdir=""
if [ -n "${REVIEW_CWD:-}" ]; then rdir="$REVIEW_CWD"; else tmpdir=$(mktemp -d); rdir="$tmpdir"; fi
cd "$rdir" 2>/dev/null || { ended "REFUSED (review folder missing: $rdir)"; exit 1; }
echo "$$ $out" > "$pidf"; trap 'rm -f "$pidf"; [ -n "$tmpdir" ] && rm -rf "$tmpdir"' EXIT
big=0; [ "$(wc -c < "$brief")" -gt $((ARGV_MAX_KB * 1024)) ] && big=1
ask="Follow the review brief on standard input exactly. Print the review; write no file."

case "$kind" in
  # Antigravity CLI, read-only plan mode, as this lab runs it; check `agy --help` for yours,
  # including whether it reads standard input (needed only for briefs over ARGV_MAX_KB).
  gemini-fast|gemini-strong)
    if [ "$kind" = gemini-fast ]; then m="$GEMINI_FAST_MODEL"; else m="$GEMINI_STRONG_MODEL"; fi
    if [ "$big" = 1 ]; then agy -p "$ask" --mode plan --sandbox --model "$m" --output-format text < "$brief" > "$out" 2>&1
    else agy -p "$(cat "$brief")" --mode plan --sandbox --model "$m" --output-format text > "$out" 2>&1; fi ;;
  codex)   # "-" makes codex exec read the prompt from standard input
    codex exec -m "$CODEX_MODEL" --sandbox read-only --skip-git-repo-check -c model_reasoning_effort="$CODEX_REVIEW_EFFORT" \
      -C "$rdir" - < "$brief" > "$out" 2>&1 ;;
  claude)  # print mode, plan (read-only) permissions, brief on standard input
    env -u CLAUDECODE claude -p --permission-mode plan "$ask" < "$brief" > "$out" 2>&1 ;;   # a separate run, not nested
  local-omp)   # a local agent reads the brief file itself: nothing leaves the machine.
    need OMP_MODEL
    clean=0; [ -d "$rdir/.git" ] || [ -f "$rdir/.git" ] && [ -z "$(git -C "$rdir" status --porcelain 2>/dev/null)" ] && clean=1
    omp -p --no-session --cwd "$rdir" --model "$OMP_MODEL" \
      "Read the review brief at $brief and follow it exactly. Print the review; write no file." > "$out" 2>&1
    # This agent can write. If the folder was clean before, park any stray edits in a stash
    # (recoverable, never deleted), so the next build round finds a clean worktree.
    if [ "$clean" = 1 ] && [ -n "$(git -C "$rdir" status --porcelain 2>/dev/null)" ]; then
      git -C "$rdir" stash push -u -q -m "stray edits by reviewer $fam on $job" && echo "NOTE: stray edits stashed" >> "$out.notes"
    fi ;;
  local-*)
    n="${kind#local-}"; u="${n}_URL"; m="${n}_MODEL"; k="${n}_KEY"
    need "$u"; need "$m"
    url="${!u}"; model="${!m}"; key="${!k:-none}"
    resp=$(jq -n --rawfile b "$brief" --arg m "$model" --arg mt "${MAX_TOKENS:-}" \
             '{model:$m, messages:[{role:"user", content:$b}]} + (if $mt == "" then {} else {max_tokens: ($mt|tonumber)} end)' \
           | curl -sS --fail-with-body --max-time $((REVIEW_MAX_MIN * 60)) -H 'Content-Type: application/json' \
               -H "Authorization: Bearer $key" -d @- "$url/chat/completions" 2> "$out.err")
    rc=$?
    if [ "$rc" -ne 0 ]; then   # surface network, timeout and HTTP errors instead of a blank review
      ended "FAILED (endpoint error, curl exit $rc: $(head -c 160 "$out.err" | tr '\n' ' ') $(printf '%s' "$resp" | head -c 160 | tr '\n' ' '))"; exit 1
    fi
    rm -f "$out.err"
    printf '%s' "$resp" | jq -r '.choices[0].message.content // "ERROR: no content in reply"' > "$out" 2>&1 ;;
  *) ended "REFUSED (unknown reviewer kind '$kind')"; exit 1 ;;
esac

if [ "$grade" = 1 ]; then   # the grader's last line decides: GRADE: BOOK or GRADE: DO-NOT-BOOK (...)
  last=$(grep -v '^[[:space:]]*$' "$out" | tail -1 | tr -d '*`' | sed -E 's/^[#[:space:]]+//')
  case "$last" in
    "GRADE: BOOK"*)        ended "BOOK" ;;
    "GRADE: DO-NOT-BOOK"*) ended "${last#GRADE: }" ;;
    *)                     ended "NO-GRADE (cut off or failed; read reviews/$fam-$job.txt)" ;;
  esac
  exit 0
fi

# The verdict is the LAST non-empty line. Reviewers often echo the prompt, which
# itself contains "VERDICT: PASS", so never grep the whole file for it. Markdown
# around it (bold, backticks, a "## VERDICT: PASS" heading) is stripped first.
norm() { tr -d '*`' | sed -E 's/^[#[:space:]]+//; s/^[Vv]erdict:?[[:space:]]*/VERDICT: /; s/^VERDICT: (PASS|HOLD)[.]?/VERDICT: \1/'; }
last=$(grep -v '^[[:space:]]*$' "$out" | tail -1 | norm)
# Some reviewers lead with the verdict instead ("## Verdict: PASS", or a bare
# "**PASS.**" as the first line). Accept that only from the first 3 lines,
# where an echoed prompt does not sit.
case "$last" in "VERDICT: "*) ;; *)
  first=$(grep -v '^[[:space:]]*$' "$out" | head -3 | norm \
    | sed -E 's/^(PASS|HOLD)([.[:space:]]|$)/VERDICT: \1\2/' | grep -E '^VERDICT: (PASS|HOLD)' | head -1)
  [ -n "$first" ] && last=$first ;; esac
case "$last" in
  "VERDICT: PASS"*) v=PASS
     # A PASS that still lists a High or a changed-line Medium counts as HOLD.
     # ("file:line" lines are the prompt's own example, in case the reviewer echoed it.)
     grep -E '^(H[0-9]+|M[0-9]+ \[changed\])' "$out" | grep -qv 'file:line' \
       && v="HOLD (PASS listed a High or changed-line Medium)" ;;
  "VERDICT: HOLD"*) v="${last#VERDICT: }" ;;
  *) if grep -Eiq "can.?not help|unable to (help|assist)|refuse" "$out"; then
       v="REFUSED (reviewer declined; read reviews/$fam-$job.txt)"
     else v="NO-VERDICT (cut off or failed; read reviews/$fam-$job.txt)"; fi ;;
esac
ended "$v"
