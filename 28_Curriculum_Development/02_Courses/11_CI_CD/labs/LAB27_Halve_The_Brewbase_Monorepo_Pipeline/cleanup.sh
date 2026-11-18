#!/usr/bin/env bash
# C11-LAB27 cleanup: remove the working folder. (Your GitHub practice repository is yours to delete.)
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab27}"
rm -rf "$LAB_DIR"
if [ "${1:-}" = "--cleaned" ]; then
  if [ ! -d "$LAB_DIR" ]; then echo "PASS nothing left behind"; else echo "FAIL leftovers"; exit 1; fi
else
  echo "cleaned $LAB_DIR"
fi
