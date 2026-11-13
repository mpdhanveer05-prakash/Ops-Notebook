#!/usr/bin/env bash
# C16-LAB06 setup: creates the working folder with the stand-in API, the starter ADR and the measuring tools.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab06}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/orders_api.py "$HERE"/files/measure.py "$HERE"/files/measure_container.sh "$HERE"/files/Dockerfile "$HERE"/files/check_adr.py "$LAB_DIR/"
cp "$HERE/files/adr.starter.md" "$LAB_DIR/adr.md"
rm -f "$LAB_DIR/measurements.csv"
echo "Lab folder ready: $LAB_DIR"
echo "Next: python3 $LAB_DIR/measure.py process $LAB_DIR/measurements.csv"
