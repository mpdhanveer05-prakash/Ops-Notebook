#!/usr/bin/env bash
# C16-LAB22 check: BIA, targets, schedule, measured RPO and extrapolated RTO, point-in-time restore, strategies, runbook.
#   bash check.sh            check ~/c16-lab22 (or $C16_LAB22_DIR)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB22_DIR:-$HOME/c16-lab22}
source "$here/files/common.sh"
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -d $base ]] || { echo "FAIL no lab at $base (run setup.sh)"; exit 1; }
W=$(winpath "$base")
"$PYTHON" - "$W" <<'PY'
import csv, json, os, re, sys
w = sys.argv[1]
fails = 0
def ok(m): print("PASS " + m)
def bad(m):
    global fails
    fails += 1
    print("FAIL " + m)
def rows(name):
    try:
        return list(csv.DictReader(open(os.path.join(w, name), encoding="utf-8")))
    except OSError:
        return []

# 1. business impact analysis
bia = rows("bia.csv")
try:
    tiers = {}
    for r in bia:
        tiers.setdefault(int(r["tier"]), []).append((float(r["rto_min"]), float(r["rpo_min"])))
    if len(bia) >= 5 and set(tiers) <= {1, 2, 3} and 1 in tiers and 3 in tiers: ok("bia.csv has %d services in tiers %s" % (len(bia), sorted(tiers)))
    else: bad("bia.csv needs at least 5 services using tiers 1 to 3 (with at least one tier 1 and one tier 3 service)")
    order = sorted(tiers)
    mono = all(max(x[0] for x in tiers[a]) <= min(x[0] for x in tiers[b]) and max(x[1] for x in tiers[a]) <= min(x[1] for x in tiers[b]) for a, b in zip(order, order[1:]))
    if mono: ok("a stricter tier never has a looser RTO or RPO than a lower tier")
    else: bad("tiers are not consistent: every tier 1 RTO and RPO must be at or below every tier 2 value, and tier 2 at or below tier 3")
    db = [r for r in bia if r["service"].strip().lower() == "orders-db"]
    if db and int(db[0]["tier"]) == 1 and float(db[0]["rpo_min"]) <= 15: ok("orders-db is tier 1 with an RPO of %s minutes (15 or less)" % db[0]["rpo_min"])
    else: bad("bia.csv needs an orders-db row in tier 1 with rpo_min of 15 or less")
    rep = [r for r in bia if r["service"].strip().lower() == "reporting"]
    if rep and int(rep[0]["tier"]) == 3: ok("reporting is tier 3")
    else: bad("reporting should be tier 3 (it can be rebuilt from orders)")
except (KeyError, ValueError) as e:
    db = []
    bad("bia.csv unreadable or incomplete: %r" % e)

# 2. targets
t = None
try:
    t = json.load(open(w + "/targets.json"))
    if db and abs(t["rto_minutes"] - float(db[0]["rto_min"])) < 1e-9 and abs(t["rpo_minutes"] - float(db[0]["rpo_min"])) < 1e-9: ok("targets.json matches the orders-db row of bia.csv (RTO %s min, RPO %s min)" % (t["rto_minutes"], t["rpo_minutes"]))
    else: bad("targets.json must equal the orders-db row of bia.csv")
    if t["rto_minutes"] <= 240 and 0 < t["rpo_minutes"] <= 15: ok("targets are within the Brewbase limits (RTO <= 240 min, RPO <= 15 min)")
    else: bad("RTO must be <= 240 minutes and RPO between 0 and 15 minutes for the orders database")
except Exception as e:
    bad("targets.json missing or invalid: %r" % e)

# 3. schedule and measured volume-loss restore
sch = None
try:
    sch = json.load(open(w + "/schedule.json"))
except Exception as e:
    bad("schedule.json missing or invalid: %r" % e)
rv = None
p = os.path.join(w, "report_volume_loss.json")
if not os.path.exists(p): bad("no report_volume_loss.json: run 'bash run.sh volume-loss'")
else:
    rv = json.load(open(p))
    if sch and rv["schedule"] == sch: ok("the volume-loss run used the current schedule.json")
    else: bad("schedule.json changed after the last volume-loss run: run 'bash run.sh volume-loss' again")
    if t and rv["measured_rpo_s"] <= t["rpo_minutes"] * 60: ok("measured RPO %.1f s is within the target %s min" % (rv["measured_rpo_s"], t["rpo_minutes"]))
    elif t: bad("measured RPO %.1f s exceeds the target %s min (%s s): ship the log more often" % (rv["measured_rpo_s"], t["rpo_minutes"], t["rpo_minutes"] * 60))
    if rv["restore"]["records_replayed"] > 0 and rv["orders_lost_at_disaster"] >= 0: ok("log replay ran: %d records replayed, %d orders lost at the disaster" % (rv["restore"]["records_replayed"], rv["orders_lost_at_disaster"]))
    else: bad("no log records were replayed: the restore must apply the shipped log to the base backup")
    try:
        rb = json.load(open(w + "/runbook.json"))
        parts = [rb["detect_min"], rb["decide_min"], rb["provision_min"], rb["validate_min"]]
        if all(x > 0 for x in parts): ok("runbook.json has positive estimates for detect, decide, provision and validate (%s min)" % sum(parts))
        else: bad("runbook.json: detect_min, decide_min, provision_min and validate_min must all be greater than 0")
        ex = rv["extrapolation"]
        total = sum(parts) + ex["restore_base_minutes"] + ex["replay_minutes"]
        if t and all(x > 0 for x in parts) and total <= t["rto_minutes"]: ok("estimated RTO %.1f min (steps %s + restore %.1f + replay %.2f) is within the target %s min" % (total, sum(parts), ex["restore_base_minutes"], ex["replay_minutes"], t["rto_minutes"]))
        elif t and all(x > 0 for x in parts): bad("estimated RTO %.1f min exceeds the target %s min" % (total, t["rto_minutes"]))
    except Exception as e:
        bad("runbook.json missing or invalid: %r" % e)

# 4. point-in-time restore: replication is not a backup
p = os.path.join(w, "report_bad_delete.json")
if not os.path.exists(p): bad("no report_bad_delete.json: run 'bash run.sh bad-delete SECONDS'")
else:
    rb = json.load(open(p))
    if rb.get("restore_target_before_bad_change"): ok("the restore target was before the bad change")
    else: bad("the restore target is not before the bad change at t=9000 s; look at audit.log")
    if rb["orders_missing"] == 0: ok("point-in-time restore recovered every order up to the target")
    else: bad("%d orders are missing from the restore" % rb["orders_missing"])
    if rb["shop7_rows_in_restore"] > rb["shop7_rows_in_replica"]: ok("the restore holds %d shop 7 orders; the replica only %d (it copied the delete)" % (rb["shop7_rows_in_restore"], rb["shop7_rows_in_replica"]))
    else: bad("the restore does not hold more shop 7 orders than the replica")

# 5. strategies
RANK = ["backup-and-restore", "pilot-light", "warm-standby", "active-active"]
TYPICAL = {"backup-and-restore": (240, 60, 5, 10), "pilot-light": (60, 15, 15, 25), "warm-standby": (15, 5, 40, 60), "active-active": (1, 0, 100, 200)}
SCEN = [("S1", 30, 5), ("S2", 1440, 1440), ("S3", 240, 15)]
st = rows("strategies.csv")
try:
    by = {r["scenario"].strip().split()[0].upper(): r for r in st}
    for key, rto, rpo in SCEN:
        r = by[key]
        s = r["strategy"].strip().lower()
        cost = float(r["cost_percent_of_production"])
        cheapest = next(x for x in RANK if TYPICAL[x][0] <= rto and TYPICAL[x][1] <= rpo)
        lo, hi = TYPICAL[s][2], TYPICAL[s][3]
        if s == cheapest and lo <= cost <= hi and len(r["reason"].split()) >= 8: ok("%s: %s at about %s percent of production cost" % (key, s, cost))
        elif s != cheapest: bad("%s: '%s' is not the cheapest strategy that meets RTO %d / RPO %d under this lab's table" % (key, s, rto, rpo))
        elif not (lo <= cost <= hi): bad("%s: cost %s percent is outside the lab's range %s-%s for %s" % (key, cost, lo, hi, s))
        else: bad("%s: give a reason of at least 8 words" % key)
except (KeyError, ValueError, StopIteration) as e:
    bad("strategies.csv needs rows S1, S2 and S3 with strategy and a numeric cost_percent_of_production: %r" % e)

# 6. runbook
rp = os.path.join(w, "runbook.md")
if not os.path.exists(rp): bad("runbook.md missing (headings Trigger, Steps, Measured results, Gaps)")
else:
    txt = open(rp, encoding="utf-8").read()
    miss = [h for h in ("trigger", "steps", "measured", "gaps") if not re.search(r"^#+\s*" + h, txt, re.I | re.M)]
    if not miss and len(txt.split()) >= 150: ok("runbook.md has the four sections (%d words)" % len(txt.split()))
    else: bad("runbook.md needs 150+ words and headings Trigger, Steps, Measured results, Gaps (missing: %s)" % (miss or "none"))
sys.exit(1 if fails else 0)
PY
exit $?
