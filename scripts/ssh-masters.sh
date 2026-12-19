#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt host names and paths to your lab before use.
# ssh-masters.sh: keep one open SSH connection per build machine, started
# from the orchestrator's own shell, so builder tools can reuse it.
#
# Problem it solves: a command-line agent can be refused access to machines
# on your own network ("host is down") although the same ssh works when you
# type it, and a sandboxed builder has no network at all. Our builders'
# compiles were meant to run on the big test machines and silently ran on
# the small orchestrator instead, until it ran out of memory (docs/07).
#
# A connection opened here stays open; anything on this machine can then
# reach the host through the local control socket, with no new network
# connection of its own:
#   ssh -o ControlMaster=no -o ControlPath="$OFFICE/locks/cm-HOST" HOST <command>
#
#   bash scripts/launch.sh ssh-masters.sh        # detached, runs forever
#
# Open the master with ControlMaster=yes ONLY. Adding -M as well asks for
# master mode twice, which turns on confirm-each-use, and every reuse is
# then refused ("Master refused session request").
# Add "ssh-masters" to ALARMS so the heartbeat reports it if it stops.
# =====================================================================
set -uo pipefail
OFFICE="${OFFICE:-$HOME/office}"
[ -f "$OFFICE/lab.env" ] && . "$OFFICE/lab.env"
HOSTS="${BUILD_HOSTS:-${TEST_HOSTS:-}}"      # ssh names of the machines builders compile on
A="$OFFICE/alerts.log"
mkdir -p "$OFFICE/locks" "$OFFICE/alarms"; echo $$ > "$OFFICE/alarms/ssh-masters.pid"
[ -n "$HOSTS" ] || { echo "BUILD_HOSTS not set" >&2; exit 1; }
exec < /dev/null
while :; do
  for h in $HOSTS; do
    [ "$h" = local ] && continue
    cp="$OFFICE/locks/cm-$h"
    ssh -o ControlMaster=no -o ControlPath="$cp" -O check "$h" > /dev/null 2>&1 && continue
    rm -f "$cp"
    if ssh -o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=20 -o ServerAliveCountMax=3 \
         -o ControlMaster=yes -o ControlPath="$cp" -o ControlPersist=yes -N -f "$h" 2>/dev/null; then
      echo "$(date '+%Y-%m-%d %H:%M') ssh-masters: connection to $h reopened" >> "$A"
    else
      # Say it once an hour, not every pass: a host that is down is already an ACTION elsewhere.
      m="$OFFICE/state/ssh-master-down.$h"; mkdir -p "$OFFICE/state"
      [ -n "$(find "$m" -mmin -60 2>/dev/null)" ] || { touch "$m"; echo "$(date '+%Y-%m-%d %H:%M') ALERT ssh-masters: cannot open a connection to $h; builders will compile locally" >> "$A"; }
    fi
  done
  sleep 30
done
