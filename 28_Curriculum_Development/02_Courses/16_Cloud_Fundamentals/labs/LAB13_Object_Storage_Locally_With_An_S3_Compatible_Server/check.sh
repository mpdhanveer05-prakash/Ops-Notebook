#!/usr/bin/env bash
# C16-LAB13 check: bucket, versioning, restored object, lifecycle rule, presigned URL that really expires.
#   bash check.sh            check the running mock (run setup.sh first)
#   bash check.sh --cleaned  confirm cleanup stopped the servers and removed the folder
set -euo pipefail
base=${C16_LAB13_DIR:-$HOME/c16-lab13}
if [[ ${1:-} == --cleaned ]]; then
  fails=0
  if [[ -e $base ]]; then echo "FAIL $base still exists"; fails=1; else echo "PASS $base is gone"; fi
  if (exec 3<>/dev/tcp/127.0.0.1/5056) 2>/dev/null; then echo "FAIL something still listens on 127.0.0.1:5056"; fails=1; else echo "PASS nothing listens on port 5056"; fi
  exit $fails
fi
[[ -d $base ]] || { echo "FAIL no lab folder at $base (run setup.sh)"; exit 1; }
cd "$base"
if [[ -x .venv/bin/python ]]; then py=.venv/bin/python; else py=.venv/Scripts/python.exe; fi
exec "$py" s3lab.py verify
