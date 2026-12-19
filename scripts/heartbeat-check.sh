#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt names, paths and limits to your lab before use.
# heartbeat-check.sh: one pass over the lab. Prints one "ACTION ..." line
# per problem and nothing when all is well. Run every 15 minutes.
#   bash scripts/heartbeat-check.sh              print ACTION lines (for the session)
#   bash scripts/heartbeat-check.sh --to-alerts  also append them to alerts.log (launchd, systemd)
#   bash scripts/heartbeat-check.sh --peek       look only: change nothing (idle-alarm.sh uses
#                                                this every minute, so dead jobs stay for the
#                                                real heartbeat to report and mark)
# Conventions shared by the other templates:
#   $OFFICE/running/<family>__<job>.pid  "<pid> <log path>" of a live job
#   $OFFICE/alarms/<alarm>.pid           "<pid>" of a running alarm
#   $OFFICE/paused/<family>              exists = lane paused on purpose (quota)
#   $OFFICE/state/alerts.handled         last alerts.log line delivered to the
#                                        orchestrator (alert-watch.sh writes it)
# =====================================================================
set -uo pipefail

OFFICE="${OFFICE:-$HOME/office}"
# shellcheck source=/dev/null
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ALERTS="$OFFICE/alerts.log"
POINTER="$OFFICE/state/alerts.handled"
FAMILIES="${FAMILIES:-cursor codex gemini deepseek}"   # worker families that should always be busy
ALARMS="${ALARMS:-alert-watch idle-alarm}"              # alarms that must be running
DISK_FLOOR_GB="${DISK_FLOOR_GB:-40}"
STUCK_MIN="${STUCK_MIN:-45}"            # job log unchanged this long = stuck
SKIP_STUCK="${SKIP_STUCK:-}"            # space-separated job names that wait by design
# A job can keep writing while it makes no progress (a retry loop). So also watch for
# finished steps and for the same line repeating (idea credited to Aakash, @aakashH242).
STEP_MARK="${STEP_MARK:-^(exit=|=== |BUILD: |VERDICT: |test result: |test .* \.\.\. (ok|FAILED|ignored))}"   # a line that means a step (or one test) finished or started
STALL_MIN="${STALL_MIN:-90}"            # no new step line this long, while the log still grows = stalled
REPEAT_MAX="${REPEAT_MAX:-20}"          # one line seen this often in the last 200 = looping
REPO_SLUG="${REPO_SLUG:-}"              # e.g. YOUR_ORG/YOUR_REPO to check main's CI with gh
# Commands that must succeed for the lab to be safe, for example a heat guard that is
# running and a GPU clock cap that is set (docs/16). One per line; each failure is an ACTION.
GUARD_CHECK_CMDS="${GUARD_CHECK_CMDS:-}"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"   # launchd's PATH omits gh's usual home
to_alerts=0; peek=0
for a in "$@"; do case "$a" in --to-alerts) to_alerts=1 ;; --peek) peek=1 ;; esac; done

mkdir -p "$OFFICE/running" "$OFFICE/alarms" "$OFFICE/state" "$OFFICE/paused"
out=()
act() { out+=("ACTION $*"); }

# 1. Every pid file: dead jobs (reported once, then renamed .dead) and stuck jobs.
for f in "$OFFICE/running/"*.pid; do
  [ -e "$f" ] || continue
  job=$(basename "$f" .pid); read -r pid log < "$f"
  if ! kill -0 "$pid" 2>/dev/null; then
    act "dead-job: $job (pid $pid gone, no ended line?)"
    [ "$peek" = 1 ] || mv -f "$f" "$f.dead"   # reported once; --peek leaves it for the real pass
    continue
  fi
  case " $SKIP_STUCK " in *" ${job#*__} "*) continue ;; esac
  case "$job" in guard__*) continue ;; esac   # PR watchers wait by design
  [ -n "${log:-}" ] && [ -f "$log" ] || continue
  if [ -n "$(find "$log" -mmin +"$STUCK_MIN" 2>/dev/null)" ]; then
    act "stuck-job: $job log unchanged for over $STUCK_MIN min"; continue
  fi
  # Progress, not just output: remember how many step lines the log had and when that number last changed.
  steps=$(grep -cE "$STEP_MARK" "$log" 2>/dev/null || true); now=$(date +%s)
  sf="$OFFICE/state/progress.$job"; read -r last_steps since < "$sf" 2>/dev/null || { last_steps=-1; since=$now; }
  if [ "$steps" != "$last_steps" ]; then since=$now; fi
  [ "$peek" = 1 ] || echo "$steps $since" > "$sf"
  [ $(( (now - since) / 60 )) -ge "$STALL_MIN" ] && act "stalled-job: $job still writing but no new step for $(( (now - since) / 60 )) min (a retry loop?)"
  # The same line over and over (numbers ignored, so changing counters and times still match).
  top=$(tail -n 200 "$log" | sed -E 's/[0-9]+/N/g' | grep -v '^[[:space:]]*$' | sort | uniq -c | sort -rn | head -1)
  n=$(echo "$top" | awk '{print $1}')
  [ -n "$n" ] && [ "$n" -ge "$REPEAT_MAX" ] && act "looping-job: $job repeats one line ${n} times in its last 200: $(echo "$top" | sed -E 's/^ *[0-9]+ //' | cut -c1-80)"
done

# 2. Idle families, skipping lanes paused on purpose.
for fam in $FAMILIES; do
  [ -e "$OFFICE/paused/$fam" ] && continue
  busy=0
  for f in "$OFFICE/running/${fam}__"*.pid; do
    [ -e "$f" ] && kill -0 "$(cut -d' ' -f1 "$f")" 2>/dev/null && busy=1
  done
  [ "$busy" = 1 ] || act "idle-worker: $fam has no running job"
done

# 3. Alarms that should be running.
for a in $ALARMS; do
  f="$OFFICE/alarms/$a.pid"
  if [ ! -e "$f" ] || ! kill -0 "$(cat "$f")" 2>/dev/null; then
    act "alarm-down: $a is not running (restart it with the background-task feature)"
  fi
done

# 4. Disk space where the office lives (add your build disk if different).
free_gb=$(df -Pk "$OFFICE" | awk 'NR==2 {print int($4/1048576)}')
[ "$free_gb" -ge "$DISK_FLOOR_GB" ] || act "disk-low: ${free_gb} GB free (floor $DISK_FLOOR_GB)"

# 5. Alert lines no watcher delivered (the watcher was down). Never appended to the
#    log itself (--to-alerts), which would only make the count grow.
if [ "$to_alerts" = 0 ]; then
  total=$( [ -f "$ALERTS" ] && wc -l < "$ALERTS" | tr -d ' ' || echo 0 )
  handled=$(cat "$POINTER" 2>/dev/null || echo 0)
  [ "$total" -le "$handled" ] || act "unhandled-alerts: $((total - handled)) lines not yet delivered"
fi

# 6. Guards that live outside this script (heat guard, clock caps, model servers).
while IFS= read -r g; do
  [ -n "$g" ] || continue
  bash -c "$g" > /dev/null 2>&1 || act "guard-down: '$g' failed (block GPU jobs until it passes)"
done <<< "$GUARD_CHECK_CMDS"

# 7. Optional: main's latest CI run (needs the gh CLI, logged in by you).
if [ -n "$REPO_SLUG" ] && command -v gh >/dev/null; then
  c=$(gh run list -R "$REPO_SLUG" --branch main --limit 1 --json conclusion -q '.[0].conclusion' 2>/dev/null)
  case "$c" in failure|cancelled|timed_out) act "main-ci-red: latest main run is $c" ;; esac
fi

# 8. Stranded rounds: a build that ended DONE with no round line after it (reviews never started,
#    and nothing said why). The job name is matched as a whole field, so names with hyphens, dots
#    or capitals count too: our first version allowed only [a-z0-9]+, never saw a "-r2" fix round,
#    and six finished builds waited half a day behind an "all OK" (docs/07).
STRAND_MIN="${STRAND_MIN:-30}"
if [ -f "$ALERTS" ] && [ "${AUTO_ROUND:-1}" = 1 ]; then
  cutoff=$(perl -MPOSIX -e 'print strftime("%Y-%m-%d %H:%M", localtime(time - 60 * $ARGV[0]))' "$STRAND_MIN")
  while IFS= read -r j; do
    [ -n "$j" ] && act "stranded-round: $j ended BUILD DONE over $STRAND_MIN min ago and nothing followed: resume it at its checks"
  done < <(tail -n 3000 "$ALERTS" | awk -v c="$cutoff" '
    $3 == "ended:" && $4 == "BUILD" { if ($7 == "DONE") t[$5] = $1 " " $2; else delete t[$5]; next }
    $3 == "ended:" && $4 == "ROUND" { delete t[$5] }
    END { for (j in t) if (t[j] < c) print j }')
fi

# 9. Builder slots: fewer live builds than the floor, or nothing ready to start (unit-feeder.sh).
#    0 = off. Idle-worker (check 2) asks "is each family doing anything"; this asks "are enough building".
BUILDER_FLOOR="${BUILDER_FLOOR:-0}"
if [ "$BUILDER_FLOOR" -gt 0 ]; then
  nb=0
  for fam in ${BUILDER_FAMILIES:-cursor codex}; do
    for f in "$OFFICE/running/${fam}__"*.pid; do
      [ -e "$f" ] && kill -0 "$(cut -d' ' -f1 "$f")" 2>/dev/null && nb=$((nb+1))
    done
  done
  [ "$nb" -ge "$BUILDER_FLOOR" ] || act "builders-below-floor: $nb of $BUILDER_FLOOR builders busy (is unit-feeder.sh running, and is the ready list stocked?)"
  [ -s "$OFFICE/ready-units.txt" ] || act "ready-list-empty: ready-units.txt has no unit to start; add the next ones that depend on nothing unmerged"
fi

# 10. Compilers on the orchestrator machine. If builds are meant to compile elsewhere (ssh-masters.sh),
#     a pile of compilers here means the redirect fell back silently. 0 = off.
ORCH_COMPILER_MAX="${ORCH_COMPILER_MAX:-0}"
if [ "$ORCH_COMPILER_MAX" -gt 0 ]; then
  nc=$(pgrep -x "${COMPILER_NAME:-rustc}" 2>/dev/null | wc -l | tr -d ' ')
  [ "$nc" -le "$ORCH_COMPILER_MAX" ] || act "orchestrator-compiling: $nc ${COMPILER_NAME:-rustc} processes here (limit $ORCH_COMPILER_MAX): builders are compiling on the orchestrator; check the connections to the build machines"
fi

# Flow checks (see flow-check.sh): busy machines are not enough; also check that work moves between steps.
if [ -x "$(dirname "$0")/flow-check.sh" ]; then
  while IFS= read -r l; do out+=("$l"); done < <(perl -e 'alarm 240; exec @ARGV' bash "$(dirname "$0")/flow-check.sh" 2>/dev/null)
fi
for line in "${out[@]+"${out[@]}"}"; do
  echo "$line"
  [ "$to_alerts" = 1 ] && echo "$(date '+%Y-%m-%d %H:%M') heartbeat $line" >> "$ALERTS"
done
exit 0
