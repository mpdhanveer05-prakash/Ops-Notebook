#!/usr/bin/env bash
# C10-LAB11 setup: copy the Northgate Mutual dossier and the case-study template into a work folder.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB11_DIR:-$HOME/c10-lab11}
mkdir -p "$base/dossier" "$base/templates" "$base/work"
cp "$here"/files/dossier/* "$base/dossier/"
cp "$here"/files/templates/* "$base/templates/"
echo "Write work/anti_patterns.md, work/plan_90_days.md and work/case_study.md in $base"
