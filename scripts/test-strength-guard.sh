#!/bin/bash
# test-strength-guard.sh [worktree]: two deterministic checks to run on a builder's uncommitted change BEFORE any
# reviewer sees it. Prints one line per problem; prints nothing when clean; exit 1 when it printed anything.
#  1. Net-removed assertions: in test or CI-policy files, more assertion lines removed than added.
#     (A builder that "fixes" a red test by deleting what it checked is the most common way agents cheat.)
#  2. Formatting: every Rust workspace the change touches must pass `cargo fmt --check`, not only the main one.
# Set ALLOW_ASSERT_DROP=1 only after a person has read the removed assertions.
set -u; W=${1:-.}; cd "$W" || exit 2; out=""
d=$(git diff HEAD; git ls-files --others --exclude-standard | while read -r f; do git diff --no-index /dev/null "$f"; done)
n=$(printf '%s\n' "$d" | awk '/^\+\+\+ /{f=$0; next} /^--- /{next} { t = (f ~ /(test|tests\/|spec|policy)/) }
  t && /^-/ && /(assert|expect\(|self\.fail|t\.throws|should_panic)/ {r++}
  t && /^\+/ && /(assert|expect\(|self\.fail|t\.throws|should_panic)/ {a++} END{ if (r > a) print r - a }')
[ -n "$n" ] && [ "${ALLOW_ASSERT_DROP:-0}" != 1 ] && out="$out
removes $n more test assertions than it adds"
for ws in $({ git diff HEAD --name-only; git ls-files --others --exclude-standard; } | grep '\.rs$' | while read -r f; do
    dd=$(dirname "$f"); top=""
    while [ "$dd" != . ] && [ "$dd" != / ]; do [ -f "$dd/Cargo.toml" ] && top=$dd; grep -q '^\[workspace\]' "$dd/Cargo.toml" 2>/dev/null && break; dd=$(dirname "$dd"); done
    [ -z "$top" ] && [ -f Cargo.toml ] && top=.; [ -n "$top" ] && echo "$top"; done | sort -u); do
  (cd "$ws" && cargo fmt --all -- --check >/dev/null 2>&1) || out="$out
cargo fmt --check fails in $ws"
done
[ -z "$out" ] && exit 0; printf '%s\n' "${out#?}"; exit 1
