#!/usr/bin/env bash
# C01-LAB07 cleanup (Ubuntu 24.04): removes the lab folder, but only if this lab created it.
set -euo pipefail
LAB="${C01_LAB07_DIR:-$HOME/c01-lab07}"

if [[ ! -e "$LAB" ]]; then
  echo "nothing to remove: $LAB does not exist"
  exit 0
fi
if [[ ! -e "$LAB/.c01-lab07" ]]; then
  echo "FAIL $LAB was not created by setup.sh (no .c01-lab07 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$LAB"
echo "removed $LAB"
