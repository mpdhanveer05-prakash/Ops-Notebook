#!/usr/bin/env bash
# C02-LAB02 cleanup: removes the work folder ~/c02-lab02 (only if setup.sh created it).
# It does not remove the baseline packages or the VMs: they are the course lab, used by every later lesson.
set -euo pipefail
LAB="${C02_LAB02_DIR:-$HOME/c02-lab02}"
if [[ ! -e "$LAB" ]]; then echo "nothing to remove: $LAB does not exist"; exit 0; fi
if [[ ! -e "$LAB/.c02-lab02" ]]; then
  echo "FAIL $LAB was not created by setup.sh (no .c02-lab02 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$LAB"
echo "removed $LAB"
