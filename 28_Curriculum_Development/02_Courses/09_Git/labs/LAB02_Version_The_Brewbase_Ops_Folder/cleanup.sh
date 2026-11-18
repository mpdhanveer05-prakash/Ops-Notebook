#!/usr/bin/env bash
# C09-LAB02 cleanup: removes ~/c09-work/lab02 (only if setup.sh created it).
# Keep your repository? Copy it first: cp -a ~/c09-work/lab02/brewbase-ops ~/brewbase-ops
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab02"
if [[ ! -e "$DIR" ]]; then echo "nothing to remove: $DIR does not exist"; exit 0; fi
if [[ ! -e "$DIR/.c09-lab02" ]]; then
  echo "FAIL $DIR was not created by setup.sh (no .c09-lab02 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$DIR"
rmdir -- "$WORK" 2>/dev/null || true
echo "removed $DIR"
