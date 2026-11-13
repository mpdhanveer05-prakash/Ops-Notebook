#!/usr/bin/env bash
# C16-LAB25 setup: generate the synthetic billing export into $C16_LAB25_DIR (default ~/c16-lab25).
# Broken start: the bill has tripled and there is no findings.json or incident_note.md yet.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB25_DIR:-$HOME/c16-lab25}
py=${PYTHON:-}
if [[ -z $py ]]; then
  if python3 -c "import sys" >/dev/null 2>&1; then py=python3; else py=python; fi
fi
mkdir -p "$work"
rm -f "$work/findings.json" "$work/incident_note.md"
"$py" "$here/files/gen_billing.py" "$work" >/dev/null
echo "Billing export written to $work/billing_export.csv ($(($(wc -l < "$work/billing_export.csv") - 1)) rows)"
echo "Orders per day: $work/orders_daily.csv"
echo "Now find why the bill tripled. Write $work/findings.json and $work/incident_note.md (see README), then run: bash check.sh"
