#!/usr/bin/env bash
# C16-LAB02 setup: create the working folder with the component list, a matrix template and the rubric.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab02}"
mkdir -p "$LAB_DIR"
cp "$HERE/files/components.csv" "$HERE/files/rubric.md" "$LAB_DIR/"

# Template: one row per component and option, learner fills model + the four responsibility columns.
if [ ! -f "$LAB_DIR/matrix.csv" ]; then
  {
    echo "component,option,model,patches,backs_up,scales,secures_access"
    tail -n +2 "$HERE/files/components.csv" | cut -d, -f1 | while read -r c; do
      for o in A B C; do
        echo "$c,$o,,,,,"
      done
    done
  } > "$LAB_DIR/matrix.csv"
fi
if [ ! -f "$LAB_DIR/recommendation.md" ]; then
  cat > "$LAB_DIR/recommendation.md" <<'EOF'
# Recommendation for Brewbase

(Write 200 to 500 words. Name one option: A, B or C. Give three reasons citing matrix rows,
the main risk and mitigation, who tests the shared items, and a section "What does not change".)

## What does not change whichever option we pick
EOF
fi
echo "Lab folder ready: $LAB_DIR"
echo "Edit $LAB_DIR/matrix.csv and $LAB_DIR/recommendation.md, then run check.sh"
