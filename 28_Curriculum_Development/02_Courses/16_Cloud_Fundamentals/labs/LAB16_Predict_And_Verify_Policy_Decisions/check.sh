#!/usr/bin/env bash
# C16-LAB16 check: predictions and explanations exist, the evaluator still agrees with the reference,
# and the new least-privilege roles pass the test cases without wildcard grants.
#   bash check.sh            check ~/c16-lab16
#   bash check.sh --cleaned  confirm cleanup removed it
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB16_DIR:-$HOME/c16-lab16}
py=${PYTHON:-python3}
command -v "$py" >/dev/null 2>&1 || py=python
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -d $base ]] || { echo "FAIL no lab folder at $base (run setup.sh)"; exit 1; }
cd "$base"

# 1. predictions: 12 lines "N Allow|Deny"
n=$(grep -cE '^([1-9]|1[0-2]) (Allow|Deny)[[:space:]]*$' predictions.txt 2>/dev/null || true)
if [[ ${n:-0} -eq 12 ]]; then pass "predictions.txt has 12 well-formed lines"; else fail "predictions.txt must contain 12 lines like '1 Allow'"; fi

# 2. the evaluator agrees with the reference decisions (proves evaluator and policies are unmodified)
"$py" policy_eval.py --policies policies/brewbase.json --requests requests_12.json --json > eval.out
if "$py" - "$here/files/expected_12.json" eval.out <<'PY'
import json, sys
exp = json.load(open(sys.argv[1]))
got = {}
for line in open(sys.argv[2]):
    line = line.strip()
    if line:
        d = json.loads(line[line.index("{"):])
        got[str(d["id"])] = d["decision"]
sys.exit(0 if got == exp else 1)
PY
then pass "evaluator output matches the reference for all 12 requests"; else fail "evaluator output differs from the reference (did you edit brewbase.json?)"; fi

# 3. how many predictions were right (information only) and that every request is explained
if [[ -f predictions.txt ]]; then
  right=$("$py" - "$here/files/expected_12.json" predictions.txt <<'PY'
import json, re, sys
exp = json.load(open(sys.argv[1]))
n = 0
for line in open(sys.argv[2]):
    m = re.match(r"^(\d+) (Allow|Deny)", line)
    if m and exp.get(m.group(1)) == m.group(2):
        n += 1
print(n)
PY
)
  echo "INFO $right of 12 predictions matched the evaluator"
fi
missing=0
for i in $(seq 1 12); do
  grep -Eq "^R$i: .{25,}" explanations.md 2>/dev/null || missing=$((missing + 1))
done
if [[ $missing -eq 0 ]]; then pass "explanations.md explains all 12 requests (lines 'R<n>: ...')"; else fail "explanations.md is missing or too short for $missing request(s)"; fi

# 4. new roles
if [[ -f policies/new_roles.json ]]; then
  if "$py" - policies/new_roles.json <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
bad = 0
for role, stmts in doc.get("identity_policies", {}).items():
    for s in stmts:
        for a in s.get("actions", []):
            if a == "*" or a.endswith(":*"):
                print("wildcard action", role, s.get("sid"), a); bad += 1
        for r in s.get("resources", []):
            if r == "*":
                print("wildcard resource", role, s.get("sid")); bad += 1
sys.exit(1 if bad else 0)
PY
  then pass "new roles use no wildcard actions or resources"; else fail "new roles contain wildcard grants"; fi
  if "$py" policy_eval.py --policies policies/brewbase.json --policies policies/new_roles.json --tests tests/new_roles_tests.json > tests.out; then
    pass "all new-role test cases pass ($(tail -n 1 tests.out))"
  else
    fail "new-role test cases fail"; grep FAIL tests.out || true
  fi
else
  fail "policies/new_roles.json is missing"
fi
exit $((fails > 0))
