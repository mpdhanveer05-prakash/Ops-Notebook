#!/usr/bin/env bash
# C01-LAB03 cleanup (Linux host path): remove the lab folder and nothing else.
# Copy os-profile.txt to your notes first if you want to keep it.
set -euo pipefail

LAB_DIR="${C01_LAB03_DIR:-$HOME/c01-lab03}"

if [ -d "$LAB_DIR" ]; then
  rm -f "$LAB_DIR/os-profile.txt"
  rmdir "$LAB_DIR" 2>/dev/null || echo "Left $LAB_DIR in place because it contains other files."
  echo "Removed lab files from $LAB_DIR"
else
  echo "Nothing to clean: $LAB_DIR does not exist"
fi
