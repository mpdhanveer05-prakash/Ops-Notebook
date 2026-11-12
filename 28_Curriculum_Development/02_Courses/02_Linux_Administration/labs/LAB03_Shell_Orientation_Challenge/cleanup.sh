#!/usr/bin/env bash
# C02-LAB03 cleanup: removes ~/c02-lab03, but only if setup.sh created it.
set -euo pipefail
LAB="${C02_LAB03_DIR:-$HOME/c02-lab03}"
if [[ ! -e "$LAB" ]]; then echo "nothing to remove: $LAB does not exist"; exit 0; fi
if [[ ! -e "$LAB/.c02-lab03" ]]; then
  echo "FAIL $LAB was not created by setup.sh (no .c02-lab03 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$LAB"
echo "removed $LAB"
