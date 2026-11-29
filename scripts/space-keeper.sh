#!/bin/bash
# space-keeper.sh: keeps every lab machine from filling, with nobody asked.
# Lesson behind it: one Linux test box ran out of disk three times in a week, and each time the lab
# waited hours for a human "yes" to a fix that had already been run twice. Once a cleanup has a reviewed
# script and the owner's standing OK, run it automatically and only report the result.
#
# Every KEEP_EVERY_MIN minutes, per machine you list in lab.env:
#   REMOTE_BUILD_HOSTS  "user@host ..."  Linux/macOS build or test hosts: under REMOTE_FLOOR_GB free,
#                       run cargo clean on build folders under REMOTE_BUILD_ROOT untouched for 2 days.
#   WSL_HOST            user@windows-host  A Windows box running builds in WSL2: under WSL_FLOOR_GB free
#                       on C:, run your WSL_SHRINK script (clean, fstrim, wsl --shutdown, diskpart compact;
#                       see docs/20-linux-and-wsl.md). At most every 6 hours.
#   Orchestrator host   once a day: ARCHIVE_SCRIPT (archive old worktrees to backup storage, verify, remove).
# Removes only rebuildable build output and verified-archived worktrees. Never source, models or evidence.
# Run it in the background; have heartbeat-check.sh raise an ACTION if it is not running.
OFFICE="${OFFICE:-$HOME/office}"
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
ALERTS="${ALERTS:-$OFFICE/alerts.log}"; S="$OFFICE/state/space-keeper"; mkdir -p "$S"
EVERY=$(( ${KEEP_EVERY_MIN:-30} * 60 ))
SSH="ssh -o BatchMode=yes -o ConnectTimeout=10"
say(){ echo "$(date '+%d %b %H:%M') ALERT space-keeper: $*" >> "$ALERTS"; }
age(){ [ -f "$S/$1" ] && echo $(( $(date +%s) - $(cat "$S/$1") )) || echo 999999; }
mark(){ date +%s > "$S/$1"; }

while true; do
  # Windows build box running WSL2: the WSL disk file never shrinks on its own.
  if [ -n "${WSL_HOST:-}" ] && [ -n "${WSL_SHRINK:-}" ] && [ "$(age wsl)" -gt 21600 ]; then
    f=$($SSH "$WSL_HOST" 'powershell -NoProfile -Command "[math]::Floor((Get-PSDrive C).Free/1GB)"' 2>/dev/null | tr -d '\0\r')
    if [[ $f =~ ^[0-9]+$ ]] && (( f < ${WSL_FLOOR_GB:-60} )); then
      mark wsl; say "$WSL_HOST C: ${f} GB free, shrinking its WSL disk"; bash "$WSL_SHRINK"
    fi
  fi
  # Orchestrator host: daily worktree archive.
  if [ -n "${ARCHIVE_SCRIPT:-}" ] && [ "$(cat "$S/day" 2>/dev/null)" != "$(date +%F)" ]; then
    date +%F > "$S/day"; bash "$ARCHIVE_SCRIPT" >/dev/null 2>&1 && say "daily worktree archive ran"
  fi
  # Remote build/test hosts.
  if [ "$(age remote)" -gt 21600 ]; then
    mark remote
    for H in ${REMOTE_BUILD_HOSTS:-}; do
      $SSH "$H" "FLOOR=${REMOTE_FLOOR_GB:-200} ROOT=${REMOTE_BUILD_ROOT:-\$HOME/build} bash -s" >/dev/null 2>&1 <<'R'
free=$(df -Pk / | awk 'NR==2{print int($4/1048576)}'); [ "$free" -ge "$FLOOR" ] && exit 0
export PATH=$HOME/.cargo/bin:$PATH
for t in "$ROOT"/*/target* "$ROOT"/*/*/target*; do
  [ -d "$t" ] || continue; pgrep -f "$(dirname "$t")" >/dev/null && continue
  [ -n "$(find "$t" -maxdepth 2 -mtime -2 -print -quit)" ] && continue
  [ -f "$(dirname "$t")/Cargo.toml" ] || continue
  cargo clean --manifest-path "$(dirname "$t")/Cargo.toml" --target-dir "$t" >/dev/null 2>&1
done
R
    done
  fi
  sleep "$EVERY"
done
