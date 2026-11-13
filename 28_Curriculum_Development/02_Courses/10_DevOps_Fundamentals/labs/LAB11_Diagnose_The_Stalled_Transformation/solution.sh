#!/usr/bin/env bash
# C10-LAB11 reference solution: copy the reference documents into the work folder.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB11_DIR:-$HOME/c10-lab11}
[[ -d $base/work ]] || { echo "run setup.sh first" >&2; exit 1; }
cp "$here"/files/reference/anti_patterns.md "$here"/files/reference/plan_90_days.md "$here"/files/reference/case_study.md "$base/work/"
