"""Compare a learner summary with the expected one (used by check.sh).
Usage: compare.py ACTUAL.json EXPECTED.json  -> prints PASS/FAIL lines, exit 1 on any FAIL."""
import json
import sys

fails = 0
def report(ok, text):
    global fails
    print(("PASS " if ok else "FAIL ") + text)
    fails += not ok

try:
    got = json.load(open(sys.argv[1], encoding="utf-8"))
except (OSError, ValueError) as e:
    print(f"FAIL summary is not valid JSON: {e}")
    sys.exit(1)
exp = json.load(open(sys.argv[2], encoding="utf-8"))
for key, want in sorted(exp["services"].items()):
    have = got.get("services", {}).get(key)
    report(have == want, f"service {key}" + ("" if have == want else f": expected {want}, got {have}"))
extra = sorted(set(got.get("services", {})) - set(exp["services"]))
report(not extra, "no unexpected services" + (f": {extra}" if extra else ""))
report(got.get("latest_tagged") == exp["latest_tagged"], f"latest_tagged is {exp['latest_tagged']}")
key = lambda e: (e.get("file"), e.get("document"), e.get("path"))
want_err = sorted(map(key, exp["errors"]))
have_err = sorted(map(key, got.get("errors", [])))
for w in want_err:
    report(w in have_err, f"schema error reported: {w[0]} document {w[1]} at {w[2]}")
report(len(have_err) == len(want_err), f"exactly {len(want_err)} schema errors (got {len(have_err)})")
sys.exit(1 if fails else 0)
