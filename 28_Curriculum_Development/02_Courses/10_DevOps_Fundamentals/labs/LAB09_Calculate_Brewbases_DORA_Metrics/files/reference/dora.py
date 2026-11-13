#!/usr/bin/env python3
"""Reference DORA calculator for C10-LAB09 (stdlib only).

Usage: python3 dora.py DATA_DIR OUT_DIR
Writes OUT_DIR/results.json (metrics per service), OUT_DIR/weekly.csv (weekly trend) and prints a table.
Definitions (see lesson C10-L09 section 4):
  * production deployments only; duplicate deploy_id rows are counted once
  * deployment frequency  = production deployments / (days / 7)            [per week]
  * change lead time      = median over (deployment, commit) pairs of deployed_at - authored_at   [hours]
  * change fail rate      = production deployments named in incidents.caused_by_deploy / production deployments [%]
  * failed deployment recovery time = median(resolved_at - started_at) of incidents with caused_by_deploy [minutes]
  * rework rate           = production deployments named in incidents.fix_deploy / production deployments [%]
"""
import csv
import json
import statistics
import sys
from datetime import datetime, timezone

FMT = "%Y-%m-%dT%H:%M:%SZ"


def t(s):
    return datetime.strptime(s, FMT).replace(tzinfo=timezone.utc)


def rows(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def pct(a, b):
    return round(100.0 * a / b, 1) if b else 0.0


def main(data, out):
    win = json.load(open(f"{data}/window.json"))
    start, days = t(win["window_start"]), win["days"]
    commits = {c["sha"]: t(c["authored_at"]) for c in rows(f"{data}/commits.csv")}
    seen, deploys = set(), []
    for d in rows(f"{data}/deployments.csv"):
        if d["env"] != "production" or d["deploy_id"] in seen:
            continue
        seen.add(d["deploy_id"])
        deploys.append(d)
    incidents = [i for i in rows(f"{data}/incidents.csv")]
    failed_ids = {i["caused_by_deploy"] for i in incidents if i["caused_by_deploy"]}
    fix_ids = {i["fix_deploy"] for i in incidents if i["fix_deploy"]}
    results, weekly = {}, []
    for svc in sorted({d["service"] for d in deploys}):
        ds = [d for d in deploys if d["service"] == svc]
        leads = []
        for d in ds:
            dt = t(d["deployed_at"])
            for sha in d["commits"].split(";"):
                if sha in commits:
                    leads.append((dt - commits[sha]).total_seconds() / 3600.0)
        inc = [i for i in incidents if i["service"] == svc and i["caused_by_deploy"]]
        rec = [(t(i["resolved_at"]) - t(i["started_at"])).total_seconds() / 60.0 for i in inc]
        nfail = sum(d["deploy_id"] in failed_ids for d in ds)
        nfix = sum(d["deploy_id"] in fix_ids for d in ds)
        half = start.timestamp() + days * 86400 / 2
        h1 = [d for d in ds if t(d["deployed_at"]).timestamp() < half]
        h2 = [d for d in ds if t(d["deployed_at"]).timestamp() >= half]
        cfr1 = pct(sum(d["deploy_id"] in failed_ids for d in h1), len(h1))
        cfr2 = pct(sum(d["deploy_id"] in failed_ids for d in h2), len(h2))
        results[svc] = {
            "deployments": len(ds),
            "deploys_per_week": round(len(ds) / (days / 7.0), 1),
            "lead_time_median_hours": round(statistics.median(leads), 1),
            "lead_time_mean_hours": round(statistics.mean(leads), 1),
            "change_fail_rate_pct": pct(nfail, len(ds)),
            "failed_deployments": nfail,
            "recovery_time_median_min": round(statistics.median(rec), 0) if rec else None,
            "rework_rate_pct": pct(nfix, len(ds)),
            "cfr_first_half_pct": cfr1,
            "cfr_second_half_pct": cfr2,
        }
        for w in range(0, (days + 6) // 7):
            lo = start.timestamp() + w * 7 * 86400
            hi = lo + 7 * 86400
            wd = [d for d in ds if lo <= t(d["deployed_at"]).timestamp() < hi]
            weekly.append({"service": svc, "week": w, "deployments": len(wd),
                           "failed": sum(d["deploy_id"] in failed_ids for d in wd),
                           "change_fail_rate_pct": pct(sum(d["deploy_id"] in failed_ids for d in wd), len(wd))})
    worst = max(results, key=lambda s: results[s]["cfr_second_half_pct"] - results[s]["cfr_first_half_pct"])
    results["_rising_instability"] = worst
    import os
    os.makedirs(out, exist_ok=True)
    json.dump(results, open(f"{out}/results.json", "w"), indent=2)
    with open(f"{out}/weekly.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(weekly[0]), lineterminator="\n")
        w.writeheader()
        w.writerows(weekly)
    for s, r in results.items():
        if s.startswith("_"):
            continue
        print(f"{s:14} {r['deployments']:4} deploys  {r['deploys_per_week']:5}/wk  lead {r['lead_time_median_hours']:6}h  "
              f"CFR {r['change_fail_rate_pct']:5}%  recovery {r['recovery_time_median_min']} min  rework {r['rework_rate_pct']}%")
    print("rising instability:", worst)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
