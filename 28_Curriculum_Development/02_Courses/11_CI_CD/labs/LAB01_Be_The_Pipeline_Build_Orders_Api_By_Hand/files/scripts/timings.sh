#!/usr/bin/env bash
# Run each pipeline stage on its own and write a Markdown timing table (timings.md).
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-timings.md}"
{
  echo "| Stage | Seconds | Result |"
  echo "|---|---|---|"
} > "$out"
total=0
for stage in deps lint test build package; do
  start=$(date +%s)
  if make --no-print-directory "$stage" > "/tmp/c11-lab01-$stage.log" 2>&1; then result=pass; else result=FAIL; fi
  secs=$(( $(date +%s) - start ))
  total=$(( total + secs ))
  echo "| $stage | $secs | $result |" >> "$out"
done
echo "| total | $total | |" >> "$out"
cat "$out"
