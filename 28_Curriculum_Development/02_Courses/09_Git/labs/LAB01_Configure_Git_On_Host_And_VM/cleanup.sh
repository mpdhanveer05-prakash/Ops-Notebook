#!/usr/bin/env bash
# C09-LAB01 cleanup: removes the test folder (only if setup.sh created it).
# Your global Git configuration is the lab's lasting result and is deliberately left in place.
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab01"
if [[ ! -e "$DIR" ]]; then echo "nothing to remove: $DIR does not exist"; exit 0; fi
if [[ ! -e "$DIR/.c09-lab01" ]]; then
  echo "FAIL $DIR was not created by setup.sh (no .c09-lab01 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$DIR"
rmdir -- "$WORK" 2>/dev/null || true
echo "removed $DIR (global Git settings kept: git config --global --list)"
