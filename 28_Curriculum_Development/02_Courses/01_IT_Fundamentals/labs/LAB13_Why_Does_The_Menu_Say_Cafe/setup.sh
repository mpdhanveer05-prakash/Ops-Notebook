#!/usr/bin/env bash
# C01-LAB13 setup: create ~/c01-lab13 and copy in the two faulty files.
#   menu_export.csv  - menu exported by the old till: Windows-1252 encoding + CRLF line endings
#   specials.csv     - weekly specials saved by an old spreadsheet: CR-only line endings
# Re-running setup resets the two faulty files and removes your fixed menu.csv,
# but leaves your excerpt.* files alone.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$HOME/c01-lab13"

mkdir -p "$WORK"
cp "$LAB_DIR/files/menu_export.csv" "$WORK/menu_export.csv"
cp "$LAB_DIR/files/specials.csv" "$WORK/specials.csv"
rm -f "$WORK/menu.csv"

echo "Lab files are ready in $WORK:"
ls -l "$WORK"
