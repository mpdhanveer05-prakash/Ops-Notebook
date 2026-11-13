#!/usr/bin/env bash
# C16-LAB23 check: fails at the broken start and passes after the three fixes, a fresh drill and an incident note.
#   bash check.sh            check ~/c16-lab23 (or $C16_LAB23_DIR)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB23_DIR:-$HOME/c16-lab23}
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

lb = json.load(open(w + "/lb.json"))["health"]
cl = json.load(open(w + "/cluster.json"))
if lb["path"] == "/readyz": ok("health check probes /readyz")
else: bad("health check probes %s; use the readiness endpoint /readyz" % lb["path"])
det = lb["interval_s"] * lb["unhealthy_threshold"]
if det <= 5: ok("detection time %.1f s (interval x threshold) is 5 s or less" % det)
else: bad("detection time is %.1f s (interval %s x threshold %s); it must be 5 s or less" % (det, lb["interval_s"], lb["unhealthy_threshold"]))
if cl.get("order_reads") == "primary": ok("order status is read from the primary")
else: bad("order_reads is %r; read-after-write needs the primary" % cl.get("order_reads"))

if not (os.path.exists(w + "/load.json") and os.path.exists(w + "/drill_report.json")):
    bad("no drill results: run 'bash drill.sh'")
else:
    rep = json.load(open(w + "/drill_report.json"))
    if rep["lb"]["health"] == lb and rep["cluster"] == cl: ok("the drill was run with the current configuration")
    else: bad("the configuration changed after the last drill: run 'bash drill.sh' again")
    ld = json.load(open(w + "/load.json"))
    if ld["total"] >= 250: ok("the drill placed %d orders" % ld["total"])
    else: bad("the drill placed only %d orders" % ld["total"])
    if ld["failed_pct"] < 5: ok("failed requests %.2f%% (under 5 percent)" % ld["failed_pct"])
    else: bad("failed requests %.2f%%; the target is under 5 percent" % ld["failed_pct"])
    if ld["stale_reads"] == 0: ok("no stale reads")
    else: bad("%d orders were read back stale (replica lag)" % ld["stale_reads"])
    try:
        b = json.load(open(w + "/lb_during.json"))["backends"]
        if not b["api-a"]["healthy"] and b["api-b"]["healthy"]: ok("during the failure the load balancer had removed api-a and kept api-b")
        else: bad("at t=20 s the load balancer still had api-a in rotation or api-b out: %s" % {k: v["healthy"] for k, v in b.items()})
    except Exception as e:
        bad("lb_during.json unreadable: %r" % e)

p = w + "/incident.md"
if not os.path.exists(p): bad("incident.md missing (headings Symptom, Cause, Fix, Prevention)")
else:
    t = open(p).read()
    heads = [h for h in ("symptom", "cause", "fix", "prevention") if re.search(r"^#+\s*" + h, t, re.I | re.M)]
    if len(heads) == 4: ok("incident.md has the four headings")
    else: bad("incident.md misses headings: %s" % sorted({"symptom", "cause", "fix", "prevention"} - set(heads)))
    low = t.lower()
    if "readyz" in low and "threshold" in low and "replica" in low and len(t.split()) >= 120: ok("incident.md names the evidence for all three faults (%d words)" % len(t.split()))
    else: bad("incident.md must be 120+ words and mention readyz, threshold and replica")
sys.exit(1 if fails else 0)
PY
exit $?
