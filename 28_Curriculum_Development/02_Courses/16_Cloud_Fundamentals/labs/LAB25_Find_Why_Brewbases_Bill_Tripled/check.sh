#!/usr/bin/env bash
# C16-LAB25 check. Prints PASS/FAIL lines; exits non-zero on any failure.
#   bash check.sh            check findings.json and incident_note.md in $C16_LAB25_DIR (default ~/c16-lab25)
#   bash check.sh --cleaned  confirm cleanup removed the work directory
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB25_DIR:-$HOME/c16-lab25}
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then echo "FAIL $work still exists"; exit 1; else echo "PASS $work is gone"; exit 0; fi
fi
py=${PYTHON:-}
if [[ -z $py ]]; then
  if python3 -c "import sys" >/dev/null 2>&1; then py=python3; else py=python; fi
fi
[[ -f $work/.answer_key.json ]] || { echo "FAIL no lab data in $work (run setup.sh)"; exit 1; }
exec "$py" "$here/files/check_findings.py" "$work"
