#!/usr/bin/env bash
# C01-LAB02 cleanup (Linux host path): remove the lab folder and nothing else.
# Copy inventory.txt and vm-plan.txt to your notes first if you want to keep them.
set -euo pipefail

LAB_DIR="${C01_LAB02_DIR:-$HOME/c01-lab02}"

if [ -d "$LAB_DIR" ]; then
  rm -f "$LAB_DIR/inventory.txt" "$LAB_DIR/vm-plan.txt"
  rmdir "$LAB_DIR" 2>/dev/null || echo "Left $LAB_DIR in place because it contains other files."
  echo "Removed lab files from $LAB_DIR"
else
  echo "Nothing to clean: $LAB_DIR does not exist"
fi
