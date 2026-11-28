#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt reviewer commands, models and endpoints before use.
# CLI flags change between versions: check each tool's --help.
# run-review.sh: send one brief to one reviewer and write exactly one
# "ended: VERDICT ..." line to the alert log (PASS, HOLD, REFUSED, ...).
#
#   run-review.sh <family>:<kind> <job> <brief.md>
#   run-review.sh gemini:gemini-fast    login-r2 ~/office/briefs/login-r2.md   # Gemini via Antigravity CLI
#   run-review.sh deepseek:local-SPARKS login-r2 ~/office/briefs/login-r2.md
#
# Kinds: gemini-fast ($GEMINI_FAST_MODEL), gemini-strong ($GEMINI_STRONG_MODEL,
# hardest reviews only), codex (read-only), local-<NAME> (an OpenAI-compatible
# endpoint: set <NAME>_URL=http://GPU_HOST:PORT/v1, <NAME>_MODEL and <NAME>_KEY,
# the endpoint's API key, kept in your environment, never in a brief). Needs jq.
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
ALERTS="$OFFICE/alerts.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
MAX_MIN="${MAX_MIN:-90}"   # time limit for a local endpoint answer
# Patterns that must never reach a cloud reviewer. Add your own internal names.
PRIVATE_RE="${PRIVATE_RE:-$HOME|/private/|PRIVATE KEY|api[_-]?key|password=}"

spec="${1:?family:kind}"; job="${2:?job}"; brief="${3:?brief file}"
fam="${spec%%:*}"; kind="${spec#*:}"
out="$OFFICE/reviews/$fam-$job.txt"
ended() { echo "$(date '+%Y-%m-%d %H:%M') ended: VERDICT $job $fam $*" >> "$ALERTS"; }
mkdir -p "$OFFICE/reviews" "$OFFICE/running" "$OFFICE/superseded"

# Local endpoints take one job at a time: re-run this script under that machine's lock.
if [[ "$kind" == local-* ]] && [ -z "${HOLDING_REVIEW_LOCK:-}" ]; then
  export HOLDING_REVIEW_LOCK=1
  exec bash "$HERE/queue-lock.sh" "$kind" bash "$0" "$@"
fi

# A newer round replaced this one while it waited: skip it (prune with touch superseded/<job>).
[ -e "$OFFICE/superseded/$job" ] && { ended "SKIPPED (superseded)"; exit 0; }
[ -s "$brief" ] || { ended "REFUSED (brief missing or empty)"; exit 1; }
grep -q 'VERDICT:' "$brief" || { ended "REFUSED (brief has no VERDICT instruction)"; exit 1; }
if [[ "$kind" != local-* ]] && grep -Eiq -- "$PRIVATE_RE" "$brief"; then
  ended "REFUSED (brief contains a private pattern; scrub it before a cloud review)"; exit 1
fi

pidf="$OFFICE/running/${fam}__${job}.pid"
echo "$$ $out" > "$pidf"; trap 'rm -f "$pidf"' EXIT

case "$kind" in
  # Gemini via the Antigravity CLI (agy); for example gemini-4-neon-high / gemini-4-carbon-high.
  # Read-only: --mode plan --sandbox. Flags as used by this lab with agy 1.5; check `agy --help` for yours.
  gemini-fast)   agy -p "$(cat "$brief")" --mode plan --sandbox --model "${GEMINI_FAST_MODEL:?set GEMINI_FAST_MODEL}" --output-format text > "$out" 2>&1 ;;
  gemini-strong) agy -p "$(cat "$brief")" --mode plan --sandbox --model "${GEMINI_STRONG_MODEL:?set GEMINI_STRONG_MODEL}" --output-format text > "$out" 2>&1 ;;
  codex)         codex exec --sandbox read-only --skip-git-repo-check "$(cat "$brief")" > "$out" 2>&1 ;;
  local-*)
    n="${kind#local-}"; u="${n}_URL"; m="${n}_MODEL"; k="${n}_KEY"
    url="${!u:-}"; model="${!m:-}"; key="${!k:-none}"
    [ -n "$url" ] && [ -n "$model" ] || { ended "REFUSED (set ${n}_URL and ${n}_MODEL)"; exit 1; }
    jq -n --rawfile b "$brief" --arg m "$model" '{model:$m, messages:[{role:"user", content:$b}]}' \
      | curl -sS --max-time $((MAX_MIN * 60)) -H 'Content-Type: application/json' \
          -H "Authorization: Bearer $key" -d @- "$url/chat/completions" \
      | jq -r '.choices[0].message.content // "ERROR: no content in reply"' > "$out" 2>&1 ;;
  *) ended "REFUSED (unknown reviewer kind '$kind')"; exit 1 ;;
esac

# The verdict is the LAST non-empty line. Reviewers often echo the prompt, which
# itself contains "VERDICT: PASS", so never grep the whole file for it.
last=$(grep -v '^[[:space:]]*$' "$out" | tail -1 | tr -d '*`')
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
