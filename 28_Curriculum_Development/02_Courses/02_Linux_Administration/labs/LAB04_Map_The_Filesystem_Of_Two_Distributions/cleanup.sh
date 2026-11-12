#!/usr/bin/env bash
# C02-LAB04 cleanup: removes ~/c02-lab04, but only if setup.sh created it. Keep a copy of your maps first if you want them.
set -euo pipefail
LAB="${C02_LAB04_DIR:-$HOME/c02-lab04}"
if [[ ! -e "$LAB" ]]; then echo "nothing to remove: $LAB does not exist"; exit 0; fi
if [[ ! -e "$LAB/.c02-lab04" ]]; then
  echo "FAIL $LAB was not created by setup.sh (no .c02-lab04 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$LAB"
echo "removed $LAB"
