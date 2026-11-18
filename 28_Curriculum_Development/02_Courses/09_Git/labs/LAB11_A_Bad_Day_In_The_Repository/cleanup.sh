#!/usr/bin/env bash
# C09-LAB11 cleanup: removes the work directory, but only if setup.sh created it.
set -euo pipefail
WORK="${C09_LAB11_DIR:-$HOME/c09-lab11}"
if [[ ! -e "$WORK" ]]; then echo "nothing to remove: $WORK does not exist"; exit 0; fi
if [[ ! -e "$WORK/.c09-lab11" ]]; then
  echo "FAIL $WORK was not created by setup.sh (no .c09-lab11 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$WORK"
echo "removed $WORK"
