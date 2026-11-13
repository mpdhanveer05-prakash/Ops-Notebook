#!/usr/bin/env bash
# C10-LAB03 setup: create the working folder with the case file and the answer templates.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab03}"
mkdir -p "$LAB_DIR"
cp "$HERE/files/case_file.md" "$LAB_DIR/case_file.md"
if [ ! -f "$LAB_DIR/scores.csv" ]; then
  cat > "$LAB_DIR/scores.csv" <<'EOT'
dimension,score,evidence
culture,,
automation,,
lean,,
measurement,,
sharing,,
EOT
fi
if [ ! -f "$LAB_DIR/westrum.md" ]; then
  cat > "$LAB_DIR/westrum.md" <<'EOT'
classification:

Evidence (copy at least two exact quotations from the case file, in double quotes, and say which Westrum behaviour each shows):

Note for the head of engineering (120 to 200 words: which single improvement first, why, and what to look for after a quarter):
EOT
fi
if [ ! -f "$LAB_DIR/improvements.csv" ]; then
  echo "dimension,action,owner,days,measure" > "$LAB_DIR/improvements.csv"
fi
echo "Lab folder ready: $LAB_DIR"
echo "Read $LAB_DIR/case_file.md, fill in scores.csv, westrum.md and improvements.csv, then run check.sh"
