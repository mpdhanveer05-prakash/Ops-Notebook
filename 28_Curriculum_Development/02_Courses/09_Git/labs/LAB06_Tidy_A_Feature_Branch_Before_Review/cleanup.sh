#!/usr/bin/env bash
# C09-LAB06 cleanup: removes ~/c09-lab06 (only if setup.sh created it). Verify with: bash check.sh --cleaned
set -euo pipefail
work="${C09_LAB06_DIR:-$HOME/c09-lab06}"
if [[ ! -e $work ]]; then echo "nothing to remove: $work does not exist"; exit 0; fi
if [[ ! -e $work/.c09-lab06 ]]; then echo "FAIL $work was not created by setup.sh; not deleting it" >&2; exit 1; fi
rm -rf -- "$work"
echo "removed $work"
