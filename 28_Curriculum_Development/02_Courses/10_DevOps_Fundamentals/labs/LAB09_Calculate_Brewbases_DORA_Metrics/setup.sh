#!/usr/bin/env bash
# C10-LAB09 setup: copy the 90-day Brewbase delivery dataset into a work folder.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB09_DIR:-$HOME/c10-lab09}
mkdir -p "$base/data" "$base/out"
cp "$here"/files/data/*.csv "$here"/files/data/window.json "$base/data/"
cat > "$base/interpretation.md" <<'TPL'
# Brewbase delivery: what the last 90 days say

(Write one page for the team. For each service: throughput and instability together, the trend, and one capability to improve.
Compare each service with its own past, not with another team. Name the service whose instability is rising.)
TPL
echo "Dataset copied to $base/data. Write your results to $base/out/results.json and your write-up to $base/interpretation.md"
