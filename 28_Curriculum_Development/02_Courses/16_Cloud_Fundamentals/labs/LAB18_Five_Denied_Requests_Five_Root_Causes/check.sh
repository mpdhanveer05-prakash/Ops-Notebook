#!/usr/bin/env bash
# C16-LAB18 check: five failing requests are allowed, twelve must-deny tests still deny, guardrails and the
# request identities are untouched, no wildcard grants were added, and the diagnosis names the right cause.
#   bash check.sh            check ~/c16-lab18
#   bash check.sh --cleaned  confirm cleanup removed it
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB18_DIR:-$HOME/c16-lab18}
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
pol=(--policies policies/guardrails.json --policies policies/account.json)

# guardrails are read-only: identical to the shipped copy
if cmp -s policies/guardrails.json "$here/files/policies/guardrails.json"; then pass "guardrails.json unchanged"; else fail "guardrails.json was modified (it belongs to the organisation)"; fi

# the five requests are the same operations as shipped (only context may change), and all are allowed now
if "$py" - requests_failing.json "$here/files/requests_failing.json" <<'PY'
import json, sys
a = json.load(open(sys.argv[1])); b = json.load(open(sys.argv[2]))
ok = len(a) == len(b) and all(x["principal"] == y["principal"] and x["action"] == y["action"] and x["resource"] == y["resource"] for x, y in zip(a, b))
sys.exit(0 if ok else 1)
PY
then pass "request log still describes the same five operations"; else fail "principal, action or resource in requests_failing.json was edited"; fi
"$py" policy_eval.py "${pol[@]}" --requests requests_failing.json --json > eval.out
allowed=$(grep -c '"decision": "Allow"' eval.out || true)
if [[ $allowed -eq 5 ]]; then pass "all 5 failing requests are now allowed"; else fail "only $allowed of 5 failing requests are allowed"; grep -v '"decision": "Allow"' eval.out | cut -c1-260 || true; fi

# twelve must-deny tests
if "$py" policy_eval.py "${pol[@]}" --tests tests/must_deny.json > tests.out; then
  pass "all 12 must-deny tests still deny ($(tail -n 1 tests.out))"
else
  fail "a must-deny test now allows access (over-broad fix)"; grep FAIL tests.out || true
fi

# no wildcard grants beyond the original backup-bucket-all
if "$py" - policies/account.json "$here/files/policies/account.json" <<'PY'
import json, sys
acc = json.load(open(sys.argv[1])); orig = json.load(open(sys.argv[2]))
def flat(d):
    return {(w, s["sid"]): (s["actions"], s["resources"]) for sect in ("identity_policies", "resource_policies")
            for w, stmts in d[sect].items() for s in stmts if s["effect"] == "Allow"}
before, after = flat(orig), flat(acc)
bad = 0
for key, (actions, resources) in after.items():
    if before.get(key) == (actions, resources):
        continue  # pre-existing statement, unchanged
    if any(a == "*" or a.endswith(":*") for a in actions) or any(r == "*" or (r.endswith("/*") and r.count("/") == 1) for r in resources):
        print("wildcard grant added or widened in", key); bad += 1
sys.exit(1 if bad else 0)
PY
then pass "no wildcard allow statements were added"; else fail "wildcard allow statements found"; fi

# diagnosis
labels=(x missing-allow explicit-deny guardrail resource-policy condition)
bad=0
for i in 1 2 3 4 5; do
  grep -Eq "^F$i: cause=${labels[$i]}\\b.{20,}" diagnosis.md 2>/dev/null || bad=$((bad + 1))
done
if [[ $bad -eq 0 ]]; then pass "diagnosis.md names the right cause for F1-F5"; else fail "diagnosis.md: $bad line(s) missing, too short or with the wrong cause (format: 'F<n>: cause=<label>. <explanation>')"; fi
exit $((fails > 0))
