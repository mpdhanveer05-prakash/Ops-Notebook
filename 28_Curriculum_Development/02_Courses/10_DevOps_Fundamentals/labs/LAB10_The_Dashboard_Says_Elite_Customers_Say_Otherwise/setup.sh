#!/usr/bin/env bash
# C10-LAB10 setup: install the raw data and the dashboard job, and seed the (wrong) dashboard numbers as the starting answer.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB10_DIR:-$HOME/c10-lab10}
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python
mkdir -p "$base/data" "$base/dashboard" "$base/out"
cp "$here"/files/data/*.csv "$here"/files/data/window.json "$base/data/"
cp "$here"/files/dashboard/dashboard_calc.py "$base/dashboard/"
"$py" "$base/dashboard/dashboard_calc.py" "$base/data" | tee "$base/dashboard/dashboard_output.txt"
cat > "$base/out/corrected.json" <<'JSON'
{
  "deploys_per_week": 144.2,
  "lead_time_median_hours": 2.3,
  "change_fail_rate_pct": 0.2,
  "recovery_time_median_min": null,
  "flow_time_median_days": null,
  "flow_wip_avg": null,
  "throughput_per_week": null,
  "flow_efficiency_pct": null
}
JSON
printf '# Findings\n\n(List each measurement defect, the evidence for it, and the corrected number.)\n' > "$base/findings.md"
echo "Work folder: $base. Fix out/corrected.json and write findings.md."
