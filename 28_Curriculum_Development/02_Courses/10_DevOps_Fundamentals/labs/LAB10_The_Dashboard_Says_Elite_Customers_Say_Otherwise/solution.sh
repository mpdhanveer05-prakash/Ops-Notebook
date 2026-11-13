#!/usr/bin/env bash
# C10-LAB10 reference solution: recompute with the corrected definitions and write the findings.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB10_DIR:-$HOME/c10-lab10}
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python
[[ -d $base/data ]] || { echo "run setup.sh first" >&2; exit 1; }
"$py" "$here/files/reference/fix.py" "$base/data" "$base/out" >/dev/null
cat > "$base/findings.md" <<'TXT'
# Findings: why the dashboard says elite

1. **Pod restarts counted as deployments.** `dashboard_calc.py` treats every row of deploy_events.csv as a deployment, but most
   rows are pod_restart, oom_kill_restart and autoscale_new_pod events. Only type pipeline_deploy is a deployment. Corrected:
   about 10 deployments per week, not 144.
2. **Lead time measured from merge, not from the first commit.** The job subtracts merged_at, so review and waiting time before
   merge vanish. From the first commit, the median is about 68 hours, not 2.3.
3. **Hotfixes and incidents not linked to the deployments that caused them.** Only 2 of 12 incidents have caused_by_pr filled in.
   Ten more are identifiable because a hotfix deployment names its incident (for example "hotfix: ... (INC-003)"); the failed
   deployment is the last pipeline deployment before the incident started. Corrected change fail rate: about 14 percent, not 0.2.
   Recovery time over the 12 linked incidents has a median of about 3.8 hours.

Flow data agrees with the customers: median flow time is about 10 days and flow efficiency is about a quarter, so most
elapsed time is waiting.
TXT
