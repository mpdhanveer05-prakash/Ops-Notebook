#!/usr/bin/env bash
# C16-LAB21 check: availability maths, your target, the measured drill, replica role, explanation.
#   bash check.sh            check ~/c16-lab21 (or $C16_LAB21_DIR)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB21_DIR:-$HOME/c16-lab21}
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
from urllib import request
w = sys.argv[1]
fails = 0
def ok(m): print("PASS " + m)
def bad(m):
    global fails
    fails += 1
    print("FAIL " + m)

lb, api, db = 0.9999, 0.995, 0.999
one = lb * api * db
two = lb * (1 - (1 - api) ** 2) * (1 - (1 - db) ** 2)
try:
    a = json.load(open(w + "/availability.json"))
    if abs(a["one_zone"] - one) < 1e-5: ok("one-zone availability %.6f is right" % one)
    else: bad("one_zone is %s; serial multiplication gives %.6f" % (a["one_zone"], one))
    if abs(a["two_zone"] - two) < 1e-5: ok("two-zone availability %.6f is right" % two)
    else: bad("two_zone is %s; expected %.6f (two api copies in parallel, db with standby, lb counted once)" % (a["two_zone"], two))
    d = (1 - two) * 730 * 60
    if abs(a["two_zone_downtime_min"] - d) < 0.3: ok("two-zone downtime %.1f min per 730-hour month is right" % d)
    else: bad("two_zone_downtime_min is %s; expected about %.1f" % (a["two_zone_downtime_min"], d))
except Exception as e:
    bad("availability.json missing or invalid: %r" % e)

t = None
try:
    t = json.load(open(w + "/targets.json"))
    if 0 < t["max_outage_seconds"] <= 30 and 0 < t["max_failed_pct"] <= 50: ok("targets are set and demanding (outage <= 30 s, failed <= 50 percent)")
    else: bad("targets must satisfy 0 < max_outage_seconds <= 30 and 0 < max_failed_pct <= 50: %s" % t)
except Exception as e:
    bad("targets.json missing or invalid: %r" % e)

if not os.path.exists(w + "/load.json") or not os.path.exists(w + "/drill_report.json"):
    bad("no drill results: run 'bash drill.sh'")
else:
    ld = json.load(open(w + "/load.json"))
    rp = json.load(open(w + "/drill_report.json"))
    if ld["total"] >= 250: ok("the load script placed %d orders" % ld["total"])
    else: bad("only %d orders were placed; the drill must run to the end" % ld["total"])
    if ld["failed"] > 0 and ld["first_bad_s"] is not None: ok("the zone loss was visible: first failing second t=%ss, outage window %ss" % (ld["first_bad_s"], ld["outage_window_s"]))
    else: bad("no failures recorded; did the drill really kill zone A?")
    if t and ld["outage_window_s"] <= t["max_outage_seconds"]: ok("measured outage %ss is within your target %ss" % (ld["outage_window_s"], t["max_outage_seconds"]))
    elif t: bad("measured outage %ss exceeds your target %ss (try a shorter PROMOTE_AFTER)" % (ld["outage_window_s"], t["max_outage_seconds"]))
    if t and ld["failed_pct"] <= t["max_failed_pct"]: ok("failed requests %.2f%% within your target %s%%" % (ld["failed_pct"], t["max_failed_pct"]))
    elif t: bad("failed requests %.2f%% exceed your target %s%%" % (ld["failed_pct"], t["max_failed_pct"]))
    if rp["acknowledged_orders"] > 0 and rp["missing_after_failover"] < rp["acknowledged_orders"] * 0.1: ok("%d of %d acknowledged orders were lost at failover (replication lag)" % (rp["missing_after_failover"], rp["acknowledged_orders"]))
    else: bad("too many acknowledged orders missing after failover: %s" % rp)
    try:
        s = json.load(request.urlopen("http://127.0.0.1:18000/lb/status", timeout=2))["backends"]
        if s["api-b"]["healthy"] and not s["api-a"]["healthy"]: ok("the load balancer serves from zone B only (api-b healthy, api-a out)")
        else: bad("unexpected load balancer state: %s" % s)
        st = json.load(request.urlopen("http://127.0.0.1:18102/status", timeout=2))
        if st["role"] == "primary": ok("db-b is the primary now")
        else: bad("db-b is still %s" % st["role"])
    except Exception as e:
        bad("cannot reach the stack: %r" % e)

ex = w + "/explanation.txt"
if os.path.exists(ex):
    tx = open(ex).read().lower()
    words = len(tx.split())
    if words >= 40 and "health" in tx and re.search(r"promot", tx) and re.search(r"lag|asynchronous|rpo", tx): ok("explanation.txt covers health check, promotion and replication lag (%d words)" % words)
    else: bad("explanation.txt needs 40+ words and must mention the health check, promotion and replication lag/RPO")
else: bad("explanation.txt missing")
sys.exit(1 if fails else 0)
PY
exit $?
