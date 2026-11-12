#!/usr/bin/env bash
# C02-LAB05 cleanup: removes /srv/brewbase-web, but only if setup.sh created it (re-runs itself with sudo).
set -euo pipefail
ROOT="${C02_LAB05_ROOT:-/srv/brewbase-web}"
if [[ $EUID -ne 0 && $ROOT == /srv/* ]]; then
  exec sudo env C02_LAB05_ROOT="$ROOT" bash "$0" "$@"
fi
if [[ ! -e "$ROOT" ]]; then echo "nothing to remove: $ROOT does not exist"; exit 0; fi
if [[ ! -e "$ROOT/.c02-lab05" ]]; then
  echo "FAIL $ROOT was not created by setup.sh (no .c02-lab05 marker); not deleting it" >&2
  exit 1
fi
rm -rf -- "$ROOT"
echo "removed $ROOT"
