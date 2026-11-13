#!/usr/bin/env bash
# C10-LAB02 setup: create the working folder with the step log and the answer template.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab02}"
mkdir -p "$LAB_DIR"
cp "$HERE/files/steps.csv" "$LAB_DIR/steps.csv"
if [ ! -f "$LAB_DIR/results.csv" ]; then
  cat > "$LAB_DIR/results.csv" <<'EOT'
metric,value
lead_time_hours,
process_time_hours,
wait_time_hours,
flow_efficiency_percent,
rolled_pca_percent,
constraint_step,
change_a_lead_time_hours,
change_b_lead_time_hours,
both_lead_time_hours,
EOT
fi
if [ ! -f "$LAB_DIR/map.md" ]; then
  cat > "$LAB_DIR/map.md" <<'EOT'
# Value stream map

(One line per step: name, team, process time, wait time before it, %C/A.)

# Constraint and justification

# Predicted effect of the two changes
EOT
fi
echo "Lab folder ready: $LAB_DIR"
echo "Fill in $LAB_DIR/results.csv and $LAB_DIR/map.md, then run check.sh"
