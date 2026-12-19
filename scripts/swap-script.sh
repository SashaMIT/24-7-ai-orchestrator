#!/usr/bin/env bash
# =====================================================================
# TEMPLATE: adapt paths to your lab before use.
# swap-script.sh: change a script that may be running, without breaking
# the copies that are running.
#
# Problem it solves: bash reads a script from disk as it runs. If you edit
# the file in place, every running copy carries on at its old byte position
# in the NEW text and runs lines it was never meant to run. In our lab one
# such edit killed a dozen finished builds before their push (docs/07).
#
# Moving a new file over the old name is safe: running copies keep the old
# file open; only new runs read the new one.
#
#   bash scripts/swap-script.sh begin  path/to/tool.sh   # prints the copy to edit
#   ... edit the printed copy ...
#   bash scripts/swap-script.sh commit path/to/tool.sh   # check, back up, move over
#   bash scripts/swap-script.sh abort  path/to/tool.sh   # throw the copy away
#
# A commit is refused if the copy fails its syntax check (.sh with bash -n,
# .py with py_compile). The old version is kept in $OFFICE/backups/.
# =====================================================================
set -uo pipefail
OFFICE="${OFFICE:-$HOME/office}"
act="${1:-}"; f="${2:-}"
[ -n "$act" ] && [ -n "$f" ] && [ -f "$f" ] || { echo "usage: swap-script.sh begin|commit|abort <existing file>" >&2; exit 2; }
next="$f.next"
case "$act" in
  begin)
    [ -e "$next" ] && { echo "refused: $next already exists (someone else is editing, or abort it first)" >&2; exit 1; }
    cp -p "$f" "$next" && echo "$next" ;;
  commit)
    [ -f "$next" ] || { echo "refused: no $next (run begin first)" >&2; exit 1; }
    cmp -s "$f" "$next" && { rm -f "$next"; echo "no change"; exit 0; }
    case "$f" in
      *.sh) bash -n "$next" || { echo "refused: $next fails bash -n; nothing changed" >&2; exit 1; } ;;
      *.py) python3 -m py_compile "$next" || { echo "refused: $next does not compile; nothing changed" >&2; exit 1; } ;;
    esac
    mkdir -p "$OFFICE/backups"
    cp -p "$f" "$OFFICE/backups/$(basename "$f").$(date +%Y%m%d-%H%M%S)" || exit 1
    live=$(pgrep -f "$(basename "$f")" | wc -l | tr -d ' ')
    mv -f "$next" "$f" && echo "swapped $f ($live running copies keep the old version; they are safe)" ;;
  abort) rm -f "$next"; echo "dropped $next" ;;
  *) echo "usage: swap-script.sh begin|commit|abort <existing file>" >&2; exit 2 ;;
esac
