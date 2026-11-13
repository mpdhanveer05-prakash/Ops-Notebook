#!/usr/bin/env bash
# C10-LAB05 setup: copies the evidence into a working folder and starts with NO incident summary (broken start).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab05}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/{timeline.csv,tickets.csv,chat.txt,org.yaml,analyse.py,check_summary.py} "$LAB_DIR/"
rm -f "$LAB_DIR/incident_summary.md"
echo "Lab folder ready: $LAB_DIR"
echo "Read the evidence, run: python3 $LAB_DIR/analyse.py $LAB_DIR  then write $LAB_DIR/incident_summary.md"
