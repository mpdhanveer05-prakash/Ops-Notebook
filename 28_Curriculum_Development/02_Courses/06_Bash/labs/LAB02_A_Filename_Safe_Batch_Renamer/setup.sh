#!/usr/bin/env bash
# C06-LAB02 setup: create ~/c06-lab02 with a receipts/ fixture (awkward names) and a starter script.
# Re-running recreates receipts/ but keeps your rename-receipts.sh.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab02"
mkdir -p "$work"
rm -rf "${work:?}/receipts"
bash "$here/files/make-fixture.sh" "$work/receipts"
cp "$here/files/expected-after.txt" "$work/"
if [[ ! -f $work/rename-receipts.sh ]]; then
  printf '%s\n' '#!/usr/bin/env bash' '# rename-receipts.sh - normalise Brewbase receipt export names (C06-LAB02)' \
    '# Usage: rename-receipts.sh [--dry-run] DIR' '' >"$work/rename-receipts.sh"
  chmod +x "$work/rename-receipts.sh"
fi
command -v shellcheck >/dev/null || echo "NOTE: install ShellCheck for the final check: sudo apt-get install -y shellcheck" >&2
echo "Fixture in $work/receipts:"
ls -b "$work/receipts"
echo
echo "Write $work/rename-receipts.sh, try it with --dry-run first, then run: bash check.sh"
