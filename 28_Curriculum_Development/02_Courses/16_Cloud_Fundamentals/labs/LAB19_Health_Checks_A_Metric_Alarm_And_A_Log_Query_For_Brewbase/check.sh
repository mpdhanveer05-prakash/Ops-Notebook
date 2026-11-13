#!/usr/bin/env bash
# C16-LAB19 check: probe path, alert rule, alert behaviour during the incident, readiness behaviour, failing request id.
#   bash check.sh            check ~/c16-lab19 (or $C16_LAB19_DIR)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB19_DIR:-$HOME/c16-lab19}
source "$here/files/common.sh"
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  if curl -s -m 1 http://127.0.0.1:18000/lb/healthz >/dev/null 2>&1; then fail "load balancer still answering on 18000"; else pass "no process left on port 18000"; fi
  exit $((fails > 0))
fi
[[ -f $base/lb.json ]] || { echo "FAIL no lab at $base (run setup.sh)"; exit 1; }
W=$(winpath "$base")

"$PYTHON" - "$W" <<'PY'
import json, os, sys, glob
w = sys.argv[1]
fails = 0
def ok(m): print("PASS " + m)
def bad(m):
    global fails
    fails += 1
    print("FAIL " + m)

lb = json.load(open(w + "/lb.json"))
if lb["health"]["path"] == "/readyz": ok("load balancer probes /readyz")
else: bad("load balancer probes %s; expected /readyz" % lb["health"]["path"])

r = json.load(open(w + "/rules.json"))["rules"][0]
if r["threshold"] <= 0.25 and r["window_s"] <= 10 and r["for_s"] <= 5: ok("alert rule is sensitive enough (threshold <= 0.25, window <= 10 s, for <= 5 s)")
else: bad("alert rule too slow or too lax: %s" % r)
if r.get("missing_data") == "breaching": ok("missing data is treated as breaching")
else: bad("missing_data is %r; for a service that should always have traffic use 'breaching'" % r.get("missing_data"))

if not os.path.exists(w + "/alerts_incident.log"):
    bad("no alerts_incident.log: run 'bash incident.sh' first")
else:
    ev = open(w + "/alerts_incident.log").read()
    if "FIRING" in ev: ok("the alert fired while inventory-api was down")
    else: bad("no FIRING event in alerts_incident.log")
    if "FIRING" in ev and "RESOLVED" in ev and ev.index("RESOLVED") > ev.index("FIRING"): ok("the alert resolved after inventory-api came back")
    else: bad("no RESOLVED event after FIRING")
    d = json.load(open(w + "/lb_during.json"))["backends"]
    if all(b["healthy"] for b in d.values()) and len(d) == 2: ok("both api replicas stayed in rotation while inventory-api was down")
    else: bad("a healthy replica was removed from rotation: %s" % d)

fr = w + "/failing_request.txt"
if not os.path.exists(fr): bad("failing_request.txt missing")
else:
    rid = open(fr).read().strip()
    found = False
    for p in glob.glob(w + "/logs/api-*.jsonl"):
        for line in open(p, encoding="utf-8"):
            j = json.loads(line)
            if j.get("request_id") == rid and j.get("status") == 502: found = True
    if found: ok("failing_request.txt names a real 502 request (%s)" % rid)
    else: bad("request id %r is not a 502 in the logs" % rid)
sys.exit(1 if fails else 0)
PY
exit $?
