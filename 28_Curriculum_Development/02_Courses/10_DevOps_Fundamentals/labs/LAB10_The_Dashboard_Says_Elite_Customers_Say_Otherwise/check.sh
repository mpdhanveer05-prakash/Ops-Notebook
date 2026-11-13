#!/usr/bin/env bash
# C10-LAB10 check: corrected metrics within tolerance of the answer key, and findings.md covers the three planted defects.
#   bash check.sh            check $C10_LAB10_DIR (default ~/c10-lab10)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work folder
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB10_DIR:-$HOME/c10-lab10}
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then echo "FAIL $base still exists"; exit 1; else echo "PASS $base is gone"; exit 0; fi
fi
[[ -f $base/out/corrected.json ]] || { echo "FAIL $base/out/corrected.json not found (run setup.sh)"; exit 1; }
"$py" - "$here/files/answer_key.json" "$base/out/corrected.json" "$base/findings.md" <<'PY'
import json, os, sys
key = json.load(open(sys.argv[1]))
try:
    got = json.load(open(sys.argv[2]))
except ValueError as e:
    print("FAIL corrected.json is not valid JSON:", e); sys.exit(1)
fails = 0
for metric, want in key["metrics"].items():
    tol = key["tolerance"][metric]
    have = got.get(metric)
    if not isinstance(have, (int, float)):
        print(f"FAIL {metric} missing or not a number"); fails += 1; continue
    limit = tol["abs"] if "abs" in tol else abs(want) * tol["rel"]
    if abs(have - want) <= limit:
        print(f"PASS {metric} = {have}")
    else:
        print(f"FAIL {metric} = {have}, expected about {want} (+/- {round(limit, 2)})"); fails += 1
text = open(sys.argv[3], encoding="utf-8").read().lower() if os.path.exists(sys.argv[3]) else ""
for name, words in key["defects"].items():
    if any(w in text for w in words):
        print(f"PASS findings mention: {name}")
    else:
        print(f"FAIL findings do not mention: {name}"); fails += 1
sys.exit(1 if fails else 0)
PY
