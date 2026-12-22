# shellcheck shell=bash
# =====================================================================
# private-words.sh: the ONE list of things that must never leave the lab.
# Not run by itself: run-review.sh reads it before a brief goes to a cloud
# reviewer, push-branch.sh before anything is pushed. Two copies of this
# list would drift apart, and the older one would miss the next repair.
#
# Home paths, private keys and common token shapes are built in. Add your
# own names (people, machines, folders, customers) in lab.env:
#   BRIEF_PRIVATE_EXTRA="internal-name|another-name"
# Case-sensitive on purpose.
#
# Whoever uses the pattern treats "grep could not read it" (exit 2) as a
# refusal. An earlier version wrote the default inside ${...:-...}, where the
# first "}" of "{20,}" ends the expression. On macOS grep then rejected the
# whole pattern, the caller took that for "nothing found", and no brief was
# ever checked.
# =====================================================================
if [ -z "${BRIEF_PRIVATE_RE:-}" ]; then
  BRIEF_PRIVATE_RE="$HOME/"'|-----BEGIN [A-Z ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9_-]{20,}'
fi
[ -z "${BRIEF_PRIVATE_EXTRA:-}" ] || BRIEF_PRIVATE_RE="$BRIEF_PRIVATE_RE|$BRIEF_PRIVATE_EXTRA"
