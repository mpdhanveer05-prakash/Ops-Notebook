#!/usr/bin/env bash
# C16-LAB27 check: the package is complete and internally consistent (CIDR, availability maths, RTO/RPO, cost arithmetic...).
#   bash check.sh            check $C16_LAB27_DIR (default ~/c16-lab27)
#   bash check.sh --cleaned  confirm cleanup removed the work directory
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB27_DIR:-$HOME/c16-lab27}
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then echo "FAIL $work still exists"; exit 1; else echo "PASS $work is gone"; exit 0; fi
fi
py=${PYTHON:-}
if [[ -z $py ]]; then
  if python3 -c "import sys" >/dev/null 2>&1; then py=python3; else py=python; fi
fi
[[ -d $work/package ]] || { echo "FAIL no workspace in $work (run setup.sh)"; exit 1; }
exec "$py" "$here/files/check_package.py" "$work"
