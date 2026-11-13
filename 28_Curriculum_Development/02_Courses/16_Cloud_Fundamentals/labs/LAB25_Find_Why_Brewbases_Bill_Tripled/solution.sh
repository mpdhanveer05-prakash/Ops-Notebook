#!/usr/bin/env bash
# C16-LAB25 reference solution: analyse the export and write findings.json and incident_note.md.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB25_DIR:-$HOME/c16-lab25}
py=${PYTHON:-}
if [[ -z $py ]]; then
  if python3 -c "import sys" >/dev/null 2>&1; then py=python3; else py=python; fi
fi
[[ -f $work/billing_export.csv ]] || { echo "run setup.sh first" >&2; exit 1; }
"$py" "$here/files/analyze.py" "$work" summary
"$py" "$here/files/analyze.py" "$work" solve >/dev/null
echo "Wrote $work/findings.json and $work/incident_note.md"
