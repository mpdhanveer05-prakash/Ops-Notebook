#!/usr/bin/env bash
# C06-LAB01 setup: create ~/c06-lab01 with the printargs helper, a sandbox of test files,
# the 20 command lines and an empty predictions file.  Safe to run again (keeps your predictions).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab01"

command -v dash >/dev/null || echo "NOTE: dash not found; on Ubuntu it is /bin/sh (package dash)." >&2

mkdir -p "$work/bin" "$work/sandbox"
install -m 0755 "$here/files/printargs" "$work/bin/printargs"
cp "$here/files/lines.txt" "$here/files/preamble.sh" "$work/"
( cd "$work/sandbox" && touch a.txt b.txt "c d.txt" notes.md .env )

if [[ ! -f $work/predictions.txt ]]; then
  {
    echo "# Write the printargs output you expect after each id, for example:  01 2: <a> <b>"
    echo "# Use ERROR if you expect the shell to fail before printargs prints anything."
    for i in $(seq -w 1 20); do echo "$i "; done
    for i in 16 17 18 19 20; do echo "d$i "; done
  } >"$work/predictions.txt"
fi
[[ -f $work/misses.md ]] || printf '%s\n' "# Misses: one line per wrong prediction, e.g.  07 I forgot that ..." >"$work/misses.md"

echo "Ready in $work:"
ls -A "$work" "$work/sandbox"
echo
echo "Next: read $work/lines.txt and $work/preamble.sh, fill in $work/predictions.txt, then run: bash check.sh"
