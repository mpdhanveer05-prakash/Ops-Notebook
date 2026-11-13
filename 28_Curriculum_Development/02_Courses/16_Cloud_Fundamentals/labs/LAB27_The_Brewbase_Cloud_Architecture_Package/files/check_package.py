#!/usr/bin/env python3
"""Check the C16-LAB27 architecture package in WORKDIR/package (standard library only).

Files: architecture.md, cidr_plan.csv, identity.csv, availability.json, dr_plan.json, monitoring.csv,
       cost_estimate.csv, review.csv, provider_mapping.csv, provider_choice.md

The checker recomputes everything that can be computed (CIDR containment and overlap, availability maths,
RTO/RPO consistency, cost arithmetic) and checks structure for the rest. It cannot judge design quality:
that is what the course rubric and a human reviewer are for.
"""
import csv
import ipaddress
import json
import re
import sys
from pathlib import Path

fails = 0


def ok(m):
    print("PASS", m)


def bad(m):
    global fails
    fails += 1
    print("FAIL", m)


def check(cond, good, badmsg):
    ok(good) if cond else bad(badmsg)
    return cond


def rows_of(p):
    with open(p, newline="", encoding="utf-8") as fh:
        rd = csv.DictReader(fh)
        rows = [r for r in rd if any((v or "").strip() for v in r.values())]
        return rows, list(rd.fieldnames or [])


def need(pkg, name):
    p = pkg / name
    if not p.exists():
        bad(f"{name} is missing")
        return None
    return p


def cols(header, want, name):
    miss = [c for c in want if c not in header]
    return check(not miss, f"{name} has the required columns", f"{name} lacks columns {miss}")


def f_architecture(pkg):
    p = need(pkg, "architecture.md")
    if not p:
        return
    t = p.read_text(encoding="utf-8")
    n = len(re.findall(r"^```mermaid\s*$", t, re.M))
    check(n >= 3, f"architecture.md has {n} Mermaid diagrams", f"architecture.md has {n} Mermaid diagrams (need network, application and data flow = 3)")
    for h in ("network", "application", "data flow"):
        check(re.search(r"^#+\s*.*" + h, t, re.M | re.I) is not None, f"architecture.md has a '{h}' section", f"architecture.md lacks a heading containing '{h}'")


def f_cidr(pkg):
    p = need(pkg, "cidr_plan.csv")
    if not p:
        return
    rows, h = rows_of(p)
    if not cols(h, ["name", "cidr", "tier", "zone"], "cidr_plan.csv"):
        return
    vpcs = [r for r in rows if r["tier"].strip().lower() == "vpc"]
    if not check(len(vpcs) == 1, "exactly one network (tier=vpc) row", f"need exactly one tier=vpc row, found {len(vpcs)}"):
        return
    try:
        net = ipaddress.ip_network(vpcs[0]["cidr"].strip())
        subs = [(r, ipaddress.ip_network(r["cidr"].strip())) for r in rows if r is not vpcs[0]]
    except ValueError as e:
        bad(f"invalid CIDR: {e}")
        return
    check(net.is_private, f"network {net} is in a private range", f"network {net} is not a private (RFC 1918) range")
    check(net.version == 4, "IPv4 plan", "this lab expects an IPv4 plan")
    outside = [r["name"] for r, s in subs if not s.subnet_of(net)]
    check(not outside, "every subnet is inside the network", f"subnets outside {net}: {outside}")
    overlaps = [(a[0]["name"], b[0]["name"]) for i, a in enumerate(subs) for b in subs[i + 1:] if a[1].overlaps(b[1])]
    check(not overlaps, "no subnets overlap", f"overlapping subnets: {overlaps}")
    zones = {r["zone"].strip() for r, _ in subs if r["zone"].strip()}
    check(len(zones) >= 2, f"subnets span {len(zones)} zones", "subnets must span at least two zones")
    tiers = {r["tier"].strip().lower() for r, _ in subs}
    check({"public", "app", "data"} <= tiers, "public, app and data tiers all present", f"tiers found {sorted(tiers)}; need public, app and data")
    for tier in ("public", "app", "data"):
        z = {r["zone"].strip() for r, _ in subs if r["tier"].strip().lower() == tier}
        check(len(z) >= 2, f"tier {tier} exists in {len(z)} zones", f"tier {tier} must exist in at least two zones")
    small = [r["name"] for r, s in subs if s.num_addresses < 16]
    check(not small, "no subnet smaller than /28", f"subnets smaller than /28: {small}")
    used = sum(s.num_addresses for _, s in subs)
    check(used <= net.num_addresses // 2, f"plan leaves growth room ({used} of {net.num_addresses} addresses allocated)", "more than half the network is allocated; leave room to grow")


def f_identity(pkg):
    p = need(pkg, "identity.csv")
    if not p:
        return
    rows, h = rows_of(p)
    if not cols(h, ["principal", "type", "role", "permissions", "mfa"], "identity.csv"):
        return
    check(len(rows) >= 5, f"{len(rows)} principals", "need at least 5 principals")
    types = {r["type"].strip().lower() for r in rows}
    check({"human", "workload"} <= types, "humans and workloads are both modelled", "model both human and workload principals")
    star = [r["principal"] for r in rows if r["type"].strip().lower() == "workload" and re.search(r"\*|admin", r["role"] + r["permissions"], re.I)]
    check(not star, "no workload has wildcard or admin permissions", f"workloads with wildcard/admin permissions: {star}")
    nomfa = [r["principal"] for r in rows if r["type"].strip().lower() == "human" and r["mfa"].strip().lower() != "yes"]
    check(not nomfa, "every human requires MFA", f"humans without MFA: {nomfa}")
    check(any("break" in (r["principal"] + r["role"]).lower() for r in rows), "a break-glass account is described", "add a break-glass principal")


def f_availability(pkg):
    p = need(pkg, "availability.json")
    if not p:
        return
    try:
        d = json.loads(p.read_text(encoding="utf-8"))
        comps = d["components"]
        a = 1.0
        for c in comps:
            n = int(c.get("copies", 1))
            a *= 1 - (1 - float(c["availability"])) ** n
        down = (1 - a) * 730 * 60
        ok("availability.json parsed")
        check(abs(float(d["composite"]) - a) < 1e-6, f"composite availability {a:.6f} recomputed correctly", f"composite {d['composite']} does not match recomputed {a:.6f}")
        check(abs(float(d["downtime_minutes_per_month"]) - down) < 0.2, f"downtime {down:.1f} min/month recomputed correctly", f"downtime_minutes_per_month {d['downtime_minutes_per_month']} does not match {down:.1f} (730 h month)")
        meets = a >= float(d["target"])
        check(bool(d["meets_target"]) == meets, f"meets_target={meets} is consistent with target {d['target']}", f"meets_target says {d['meets_target']} but composite {a:.6f} vs target {d['target']} gives {meets}")
        check(any(int(c.get("copies", 1)) >= 2 for c in comps), "at least one component is redundant", "no redundant component; a highly available design needs at least one with copies >= 2")
        check(len(comps) >= 4, f"{len(comps)} components in the chain", "model at least 4 components in the request path")
    except (KeyError, ValueError, TypeError) as e:
        bad(f"availability.json invalid or incomplete: {e!r}")


def f_dr(pkg):
    p = need(pkg, "dr_plan.json")
    if not p:
        return
    try:
        d = json.loads(p.read_text(encoding="utf-8"))
        rto, rpo = float(d["rto_minutes"]), float(d["rpo_minutes"])
        check(d["strategy"] in ("backup-and-restore", "pilot-light", "warm-standby", "active-active"), f"strategy {d['strategy']}", "strategy must be backup-and-restore, pilot-light, warm-standby or active-active")
        check(float(d["backup_interval_minutes"]) <= rpo, "backup interval is within the RPO", f"backup interval {d['backup_interval_minutes']} min exceeds RPO {rpo:g} min")
        check(float(d["restore_time_estimate_minutes"]) <= rto, "estimated restore time is within the RTO", f"restore estimate {d['restore_time_estimate_minutes']} min exceeds RTO {rto:g} min")
        check(0 < float(d["restore_test_frequency_days"]) <= 90, "restore is tested at least quarterly", "restore_test_frequency_days must be between 1 and 90")
        check(bool(str(d.get("backup_location", "")).strip()), "backup location stated", "state backup_location (it must not be the production VM or zone)")
    except (KeyError, ValueError, TypeError) as e:
        bad(f"dr_plan.json invalid or incomplete: {e!r}")


def f_monitoring(pkg):
    p = need(pkg, "monitoring.csv")
    if not p:
        return
    rows, h = rows_of(p)
    if not cols(h, ["signal", "type", "threshold", "severity", "notify", "runbook"], "monitoring.csv"):
        return
    alerts = [r for r in rows if r["type"].strip().lower() == "alert"]
    check(len(alerts) >= 6, f"{len(alerts)} alerts defined", "define at least 6 alerts")
    empty = [r["signal"] for r in alerts if not r["notify"].strip() or not r["runbook"].strip()]
    check(not empty, "every alert has a recipient and a runbook", f"alerts without notify or runbook: {empty}")
    low = " ".join(r["signal"].lower() for r in rows)
    for kw in ("availability", "error", "latency", "disk", "backup", "cost"):
        check(kw in low, f"a signal covering '{kw}'", f"no monitoring signal mentions '{kw}'")


def f_cost(pkg):
    p = need(pkg, "cost_estimate.csv")
    if not p:
        return
    rows, h = rows_of(p)
    if not cols(h, ["item", "provider", "region", "quantity", "unit", "unit_price", "monthly"], "cost_estimate.csv"):
        return
    items = [r for r in rows if r["item"].strip().lower() != "total"]
    tot = [r for r in rows if r["item"].strip().lower() == "total"]
    check(len(items) >= 8, f"{len(items)} cost lines", "need at least 8 cost lines")
    try:
        mism = [r["item"] for r in items if abs(float(r["quantity"]) * float(r["unit_price"]) - float(r["monthly"])) > 0.01]
        check(not mism, "every line: quantity x unit_price = monthly", f"arithmetic mismatch on: {mism}")
        s = sum(float(r["monthly"]) for r in items)
        check(len(tot) == 1 and abs(float(tot[0]["monthly"]) - s) <= 0.02, f"total row equals the sum ({s:.2f})", "need one 'total' row equal to the sum of the lines")
    except ValueError as e:
        bad(f"non-numeric value in cost_estimate.csv: {e}")
    check(len({r["provider"].strip() for r in items}) == 1, "one provider only", "the estimate must use one provider")
    low = " ".join(r["item"].lower() for r in items)
    for label, kws in (("NAT", ("nat",)), ("load balancer", ("load balancer", "lb")), ("public IP", ("ip",)), ("backups or snapshots", ("snapshot", "backup")), ("logs", ("log",)), ("cross-zone traffic", ("cross-zone", "cross zone"))):
        check(any(k in low for k in kws), f"hidden cost included: {label}", f"hidden cost missing from estimate: {label}")


def f_review(pkg):
    p = need(pkg, "review.csv")
    if not p:
        return
    rows, h = rows_of(p)
    if not cols(h, ["id", "pillar", "finding", "severity", "owner", "action"], "review.csv"):
        return
    seen = {r["pillar"].strip().lower().replace(" ", "-").replace("isation", "ization") for r in rows}
    want = {"operational-excellence", "security", "reliability", "performance-efficiency", "cost-optimization", "sustainability"}
    check(want <= seen, "review covers all six pillars", f"pillars missing from review.csv: {sorted(want - seen)}")
    check(len(rows) >= 8, f"{len(rows)} review findings", "need at least 8 findings")
    check(all(r["owner"].strip() and r["action"].strip() for r in rows), "every finding has an owner and an action", "every finding needs an owner and an action")


def f_mapping(pkg):
    p = need(pkg, "provider_mapping.csv")
    if not p:
        return
    rows, h = rows_of(p)
    if not cols(h, ["building_block", "aws", "azure", "gcp"], "provider_mapping.csv"):
        return
    check(len(rows) >= 10, f"{len(rows)} building blocks mapped", "map at least 10 building blocks")
    blank = [r["building_block"] for r in rows if not all(r[c].strip() for c in ("aws", "azure", "gcp"))]
    check(not blank, "every block has a service name for all three providers", f"blocks with a missing provider column: {blank}")
    low = " ".join(r["building_block"].lower() for r in rows)
    for kw in ("compute", "network", "load", "database", "object", "identity", "secret", "monitor", "log", "cost"):
        check(kw in low, f"mapping covers '{kw}'", f"no building block mentions '{kw}'")


def f_choice(pkg):
    p = need(pkg, "provider_choice.md")
    if not p:
        return
    t = p.read_text(encoding="utf-8")
    words = len(re.findall(r"\w+", t))
    check(words >= 80, f"provider choice has {words} words", f"provider_choice.md has {words} words (need at least 80)")
    low = t.lower()
    for kw in ("career", "employer", "region", "trade-off"):
        check(kw in low or (kw == "trade-off" and "tradeoff" in low), f"provider choice mentions '{kw}'", f"provider_choice.md should discuss '{kw}'")


def main(work):
    pkg = Path(work) / "package"
    if not pkg.is_dir():
        sys.exit("FAIL no package folder (run setup.sh)")
    for fn in (f_architecture, f_cidr, f_identity, f_availability, f_dr, f_monitoring, f_cost, f_review, f_mapping, f_choice):
        fn(pkg)


if __name__ == "__main__":
    main(sys.argv[1])
    sys.exit(1 if fails else 0)
