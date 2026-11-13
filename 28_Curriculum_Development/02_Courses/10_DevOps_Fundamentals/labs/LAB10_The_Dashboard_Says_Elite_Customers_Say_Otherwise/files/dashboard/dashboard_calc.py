#!/usr/bin/env python3
"""The checkout team's metrics dashboard job, as it runs today (read it; it contains bugs).

Usage: python3 dashboard_calc.py DATA_DIR
Prints the numbers the dashboard shows.
"""
import csv
import json
import statistics
import sys
from datetime import datetime, timezone

FMT = "%Y-%m-%dT%H:%M:%SZ"
t = lambda s: datetime.strptime(s, FMT).replace(tzinfo=timezone.utc)
rows = lambda p: list(csv.DictReader(open(p, newline="", encoding="utf-8")))


def main(data):
    win = json.load(open(f"{data}/window.json"))
    events = rows(f"{data}/deploy_events.csv")
    prs = {p["pr"]: p for p in rows(f"{data}/pull_requests.csv")}
    incidents = rows(f"{data}/incidents.csv")

    # "A deployment is any event that changes what is running in the cluster."
    deployments = events
    per_day = len(deployments) / win["days"]

    # "Lead time is how long a merged change takes to reach production."
    leads = []
    for e in events:
        if e["type"] == "pipeline_deploy" and e["pr"] in prs:
            leads.append((t(e["ts"]) - t(prs[e["pr"]]["merged_at"])).total_seconds() / 3600)
    lead = statistics.median(leads)

    # "Change fail rate is the share of deployments that caused an incident."
    caused = [i for i in incidents if i["caused_by_pr"]]
    cfr = 100.0 * len(caused) / len(deployments)

    print(f"deployments per day : {per_day:.1f}")
    print(f"median lead time    : {lead:.1f} hours")
    print(f"change fail rate    : {cfr:.2f} %")


if __name__ == "__main__":
    main(sys.argv[1])
