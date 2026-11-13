#!/usr/bin/env python3
"""Reference corrected metrics for C10-LAB10 (stdlib only).

Usage: python3 fix.py DATA_DIR OUT_DIR   -> OUT_DIR/corrected.json
Corrections:
  1. a deployment is a pipeline_deploy event (pod restarts, OOM restarts and autoscaler pods are not deployments)
  2. change lead time starts at the first commit of the pull request, not at merge
  3. incidents are linked to the last pipeline deployment before they started; hotfix deployments name their incident
Flow metrics come from work_items.csv.
"""
import csv
import json
import os
import re
import statistics
import sys
from datetime import datetime, timedelta, timezone

FMT = "%Y-%m-%dT%H:%M:%SZ"
t = lambda s: datetime.strptime(s, FMT).replace(tzinfo=timezone.utc)
rows = lambda p: list(csv.DictReader(open(p, newline="", encoding="utf-8")))


def main(data, out):
    win = json.load(open(f"{data}/window.json"))
    start = t(win["window_start"])
    end = start + timedelta(days=win["days"])
    events = rows(f"{data}/deploy_events.csv")
    prs = {p["pr"]: p for p in rows(f"{data}/pull_requests.csv")}
    incidents = rows(f"{data}/incidents.csv")
    deps = [e for e in events if e["type"] == "pipeline_deploy"]
    deps.sort(key=lambda e: e["ts"])
    leads = [(t(e["ts"]) - t(prs[e["pr"]]["first_commit_at"])).total_seconds() / 3600 for e in deps if e["pr"] in prs]
    hotfix_for = {}
    for e in deps:
        m = re.search(r"\((INC-\d+)\)", e["message"])
        if m and e["message"].startswith("hotfix"):
            hotfix_for[m.group(1)] = e
    failed = set()
    rec = []
    for i in incidents:
        prior = [e for e in deps if e["ts"] < i["started_at"]]
        if prior and (i["caused_by_pr"] or i["incident_id"] in hotfix_for):
            failed.add(prior[-1]["event_id"])
            rec.append((t(i["resolved_at"]) - t(i["started_at"])).total_seconds() / 60)
    n = len(deps)
    # flow metrics
    items = rows(f"{data}/work_items.csv")
    done = [x for x in items if x["done_at"]]
    flow = [(t(x["done_at"]) - t(x["started_at"])).total_seconds() / 3600 for x in done]
    active = sum(float(x["active_hours"]) for x in done)
    wip = []
    for d in range(win["days"]):
        at = start + timedelta(days=d)
        wip.append(sum(1 for x in items if t(x["started_at"]) <= at and (not x["done_at"] or t(x["done_at"]) > at)))
    res = {
        "deploys_per_week": round(n / (win["days"] / 7.0), 1),
        "lead_time_median_hours": round(statistics.median(leads), 1),
        "change_fail_rate_pct": round(100.0 * len(failed) / n, 1),
        "recovery_time_median_min": round(statistics.median(rec)),
        "linked_incidents": len(rec),
        "flow_time_median_days": round(statistics.median(flow) / 24, 1),
        "flow_wip_avg": round(statistics.mean(wip), 1),
        "throughput_per_week": round(len([x for x in done if start <= t(x["done_at"]) < end]) / (win["days"] / 7.0), 1),
        "flow_efficiency_pct": round(100.0 * active / sum(flow), 1),
    }
    os.makedirs(out, exist_ok=True)
    json.dump(res, open(f"{out}/corrected.json", "w"), indent=2)
    print(json.dumps(res, indent=2))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
