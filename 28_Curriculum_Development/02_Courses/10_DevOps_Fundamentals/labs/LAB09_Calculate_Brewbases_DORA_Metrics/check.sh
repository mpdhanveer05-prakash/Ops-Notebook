#!/usr/bin/env bash
# C10-LAB09 check: results.json within tolerance of the answer key for all three services, and the write-up names
# the service with rising instability.
#   bash check.sh            check $C10_LAB09_DIR (default ~/c10-lab09)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work folder
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB09_DIR:-$HOME/c10-lab09}
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then echo "FAIL $base still exists"; exit 1; else echo "PASS $base is gone"; exit 0; fi
fi
[[ -f $base/out/results.json ]] || { echo "FAIL $base/out/results.json not found"; exit 1; }
"$py" - "$here/files/answer_key.json" "$base/out/results.json" "$base/interpretation.md" <<'PY'
import json, os, re, sys
key = json.load(open(sys.argv[1]))
try:
    got = json.load(open(sys.argv[2]))
except ValueError as e:
    print("FAIL results.json is not valid JSON:", e); sys.exit(1)
fails = 0
for svc, exp in key["services"].items():
    for metric, want in exp.items():
        tol = key["tolerance"][metric]
        have = (got.get(svc) or {}).get(metric)
        if have is None:
            print(f"FAIL {svc} {metric} missing"); fails += 1; continue
        limit = tol["abs"] if "abs" in tol else abs(want) * tol["rel"]
        if abs(have - want) <= limit:
            print(f"PASS {svc} {metric} = {have}")
        else:
            print(f"FAIL {svc} {metric} = {have}, expected about {want} (+/- {round(limit, 2)})"); fails += 1
text = open(sys.argv[3], encoding="utf-8").read() if os.path.exists(sys.argv[3]) else ""
names = key["rising_instability"]
if re.search(names, text) and re.search(r"ris(ing|es|en)|increas|worsen|climb|growing", text, re.I):
    print(f"PASS write-up names {names} as the service with rising instability")
else:
    print(f"FAIL write-up should name the service whose instability is rising and say it is rising"); fails += 1
sys.exit(1 if fails else 0)
PY
