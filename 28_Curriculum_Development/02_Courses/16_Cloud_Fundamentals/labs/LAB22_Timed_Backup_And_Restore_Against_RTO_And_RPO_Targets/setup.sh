#!/usr/bin/env bash
# C16-LAB22 setup: create the working directory with the model, the starter schedule and a scenario helper.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB22_DIR:-$HOME/c16-lab22}
source "$here/files/common.sh"
mkdir -p "$base"
cp "$here/files/drlab.py" "$here/files/common.sh" "$here/files/run.sh" "$base/"
# Starter schedule: a base backup every 4 hours and the log shipped every 30 minutes. It does NOT meet a sensible RPO yet.
[[ -f $base/schedule.json ]] || echo '{"base_backup_every_s": 14400, "wal_ship_every_s": 1800}' >"$base/schedule.json"
[[ -f $base/bia.csv ]] || echo 'service,tier,rto_min,rpo_min,reason' >"$base/bia.csv"
[[ -f $base/strategies.csv ]] || echo 'scenario,strategy,cost_percent_of_production,reason' >"$base/strategies.csv"
[[ -f $base/runbook.json ]] || echo '{"detect_min": 0, "decide_min": 0, "provision_min": 0, "validate_min": 0}' >"$base/runbook.json"
echo "LAB22 ready in $base. Read the README; start with bia.csv. Run scenarios with: bash run.sh volume-loss"
