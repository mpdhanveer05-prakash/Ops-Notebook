#!/usr/bin/env bash
# C16-LAB20 check: reads the results of run_test.sh (autoscaler.log, load.json) and your explanation.txt.
#   bash check.sh            check ~/c16-lab20 (or $C16_LAB20_DIR)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB20_DIR:-$HOME/c16-lab20}
source "$here/files/common.sh"
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  if curl -s -m 1 http://127.0.0.1:18000/lb/healthz >/dev/null 2>&1; then fail "load balancer still answering on 18000"; else pass "no process left on port 18000"; fi
  exit $((fails > 0))
fi
[[ -f $base/lb.json ]] || { echo "FAIL no lab at $base (run setup.sh)"; exit 1; }
W=$(winpath "$base")
"$PYTHON" - "$W" <<'PY'
import json, os, re, sys
w = sys.argv[1]
fails = 0
def ok(m): print("PASS " + m)
def bad(m):
    global fails
    fails += 1
    print("FAIL " + m)

if not os.path.exists(w + "/autoscaler.log") or not os.path.exists(w + "/load.json"):
    print("FAIL no results: edit autoscaler.py and run 'bash run_test.sh' first"); sys.exit(1)
ev = [json.loads(l) for l in open(w + "/autoscaler.log") if l.strip()]
scales = [e for e in ev if e["event"] == "scale"]
counts = [2] + [e["to"] for e in scales]
if max(counts) >= 4: ok("scaled out to %d replicas under load" % max(counts))
else: bad("peak was only %d replicas; the load needs at least 4" % max(counts))
if min(counts) >= 2 and max(counts) <= 6: ok("replica count stayed between 2 and 6")
else: bad("replica count left the 2..6 range: %s" % counts)
dirs = [1 if b > a else -1 for a, b in zip(counts, counts[1:])]
rev = sum(1 for a, b in zip(dirs, dirs[1:]) if a != b)
if rev <= 1: ok("no flapping: direction changed %d time(s) (up then down is expected)" % rev)
else: bad("flapping: direction changed %d times; sequence %s" % (rev, counts))
last = [e for e in ev if e["event"] == "sample"][-1]["replicas"] if any(e["event"] == "sample" for e in ev) else counts[-1]
if scales and scales[-1]["to"] <= 3 or last <= 3: ok("scaled back in after the load dropped (ended at %d)" % min(last, counts[-1]))
else: bad("still at %d replicas after the quiet phase" % counts[-1])
load = json.load(open(w + "/load.json"))
if load["failed_pct"] < 5: ok("fewer than 5 percent failed requests (%.2f%%)" % load["failed_pct"])
else: bad("%.2f%% of orders failed during scaling" % load["failed_pct"])
ex = w + "/explanation.txt"
if os.path.exists(ex):
    t = open(ex).read()
    if len(t.split()) >= 30 and re.search(r"auto ?scaling group|virtual machine scale set|vmss|managed instance group|\bmig\b", t, re.I): ok("explanation.txt names the managed cloud service")
    else: bad("explanation.txt needs 30+ words and the name of the cloud autoscaling service (AWS, Azure or Google Cloud)")
else: bad("explanation.txt missing")
sys.exit(1 if fails else 0)
PY
exit $?
