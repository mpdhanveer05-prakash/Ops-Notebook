#!/usr/bin/env bash
# C10-LAB04 setup: create the working folder with the simulator and empty result files.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab04}"
mkdir -p "$LAB_DIR"
cp "$HERE/files/sim.py" "$LAB_DIR/sim.py"
[ -f "$LAB_DIR/results.csv" ] || echo "wip,batch,throughput,lead_time" > "$LAB_DIR/results.csv"
[ -f "$LAB_DIR/explanation.md" ] || printf '# What the runs show\n\n' > "$LAB_DIR/explanation.md"
echo "Lab folder ready: $LAB_DIR"
echo "Run:  python3 $LAB_DIR/sim.py --wip 6 --batch 1   (use python if python3 is not found)"
echo "Add one line per run to $LAB_DIR/results.csv, write explanation.md, then run check.sh"
