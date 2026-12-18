#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt to your AI command-line tool before use.
# account-pacer.sh <tool args...>: run a CLI AI tool on whichever of several
# subscription accounts can best afford the call right now.
#
# Why: with two subscriptions for the same reviewer, "use the account with
# the most left" drains the new account first and lets the old one's last
# allowance expire unused at its weekly reset. We score each account by
# (weekly % left) / (hours until its own reset): the % per hour it can still
# spend. The highest score wins, so both accounts run out together at their
# resets (about 14% a day each on a weekly plan) and nothing is wasted.
#
# Each account lives in its own HOME folder, signed in once by its owner:
#   HOME=/path/to/account-2 your-tool login
# Usage per account is cached for 20 minutes.
# =====================================================================
TOOL=${TOOL:?set TOOL to the real CLI binary}
ACCOUNTS=${ACCOUNTS:?set ACCOUNTS to a space-separated list of HOME folders}
CACHE=${CACHE:-$HOME/.account-pacer-usage}
# usage <home>: print "weekly_left_percent fivehour_left_percent reset_time_ISO8601_UTC".
# Adapt this to your tool's usage command and output.
usage(){ HOME="$1" "$TOOL" -p "/usage" </dev/null 2>/dev/null | awk -F'\t' '/Weekly/{w=$3; r=$4} /Five Hour/{f=$3} END{gsub("%","",w); gsub("%","",f); print (w==""?0:w), (f==""?0:f), (r==""?"none":r)}'; }
if [ ! -s "$CACHE" ] || [ -n "$(find "$CACHE" -mmin +20 2>/dev/null)" ]; then
  for a in $ACCOUNTS; do echo "$a $(usage "$a")"; done > "$CACHE.new" && mv -f "$CACHE.new" "$CACHE"
fi
NOW=$(date -u +%s)
PICK=$(while read -r a w f r; do
  t=$(date -ju -f "%Y-%m-%dT%H:%M:%SZ" "$r" +%s 2>/dev/null || date -ud "$r" +%s 2>/dev/null || echo $((NOW+604800)))
  h=$(( (t-NOW)/3600 )); [ "$h" -lt 1 ] && h=1; echo "$a $w $f $h"
done < "$CACHE" | awk '$3>5 { s=$2/$4; if (s>best) { best=s; a=$1 } } END { print a }')
[ -n "$PICK" ] || PICK=${ACCOUNTS%% *}
HOME="$PICK" exec "$TOOL" "$@"
