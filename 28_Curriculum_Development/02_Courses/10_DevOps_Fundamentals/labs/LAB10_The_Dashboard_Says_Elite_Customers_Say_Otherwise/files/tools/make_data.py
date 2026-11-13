#!/usr/bin/env python3
"""Generate the fictional 'checkout team' raw data for C10-LAB10 (deterministic, stdlib only).
Usage: python3 make_data.py OUTDIR
"""
import csv
import json
import random
import sys
from datetime import datetime, timedelta, timezone

START = datetime(2026, 9, 7, tzinfo=timezone.utc)  # Monday
DAYS = 60
FMT = "%Y-%m-%dT%H:%M:%SZ"
ts = lambda d: d.strftime(FMT)


def main(out):
    rnd = random.Random(10)
    deploys, events, incidents, prs = [], [], [], []
    n_pr = n_ev = 0
    # pipeline deployments: ~1.6 per weekday
    for day in range(DAYS):
        d = START + timedelta(days=day)
        if d.weekday() >= 5:
            continue
        k = 1 + (rnd.random() < 0.6)
        for _ in range(k):
            n_pr += 1
            merged = d + timedelta(hours=rnd.uniform(8, 16))
            dep = merged + timedelta(minutes=rnd.randint(10, 240))
            first = merged - timedelta(hours=rnd.uniform(20, 110))
            prs.append(dict(pr=f"PR-{n_pr}", first_commit_at=ts(first), merged_at=ts(merged)))
            deploys.append(dict(ts=dep, pr=f"PR-{n_pr}", message=f"feat/fix: change {n_pr}", failed=False))
    deploys.sort(key=lambda x: x["ts"])
    # choose failures: rate rises over the window; about 12-14 in total
    n = len(deploys)
    for i, dep in enumerate(deploys):
        p = 0.04 + 0.22 * (i / n)
        dep["failed"] = rnd.random() < p
    inc_no = 0
    hotfixes = []
    for dep in list(deploys):
        if not dep["failed"]:
            continue
        inc_no += 1
        s = dep["ts"] + timedelta(minutes=rnd.randint(8, 50))
        # only the first two incidents were ever linked to a deploy by the incident tool
        linked = dep["pr"] if inc_no <= 2 else ""
        r = s + timedelta(minutes=rnd.randint(40, 330))
        incidents.append(dict(incident_id=f"INC-{inc_no:03d}", started_at=ts(s), resolved_at=ts(r),
                              caused_by_pr=linked, source="customer reports"))
        hotfixes.append(dict(ts=r - timedelta(minutes=5), pr="", message=f"hotfix: restore checkout totals (INC-{inc_no:03d})",
                             failed=False))
    all_dep = sorted(deploys + hotfixes, key=lambda x: x["ts"])
    for d in all_dep:
        n_ev += 1
        events.append(dict(event_id=f"E{n_ev:05d}", ts=ts(d["ts"]), type="pipeline_deploy", pr=d["pr"], message=d["message"]))
    # pod restarts and autoscaler pods: noise that the dashboard wrongly counts as deployments
    for day in range(DAYS):
        for _ in range(rnd.randint(14, 24)):
            n_ev += 1
            events.append(dict(event_id=f"E{n_ev:05d}", ts=ts(START + timedelta(days=day, seconds=rnd.randint(0, 86399))),
                               type=rnd.choice(["pod_restart", "pod_restart", "autoscale_new_pod", "oom_kill_restart"]),
                               pr="", message=""))
    events.sort(key=lambda e: e["ts"])

    def write(name, rows, fields):
        with open(f"{out}/{name}", "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=fields, extrasaction="ignore", lineterminator="\n")
            w.writeheader()
            w.writerows(rows)

    write("deploy_events.csv", events, ["event_id", "ts", "type", "pr", "message"])
    write("pull_requests.csv", prs, ["pr", "first_commit_at", "merged_at"])
    write("incidents.csv", incidents, ["incident_id", "started_at", "resolved_at", "caused_by_pr", "source"])
    json.dump({"window_start": ts(START), "days": DAYS}, open(f"{out}/window.json", "w"), indent=2)

    # work items for the flow-metrics part
    items = []
    for i in range(1, 49):
        created = START + timedelta(days=rnd.uniform(-10, 45))
        started = created + timedelta(days=rnd.uniform(0.5, 9))
        flow_h = rnd.uniform(36, 420)
        done = started + timedelta(hours=flow_h)
        active = flow_h * rnd.uniform(0.12, 0.4)
        items.append(dict(item=f"CHK-{100 + i}", created_at=ts(created), started_at=ts(started),
                          done_at=ts(done) if done < START + timedelta(days=DAYS) else "", active_hours=round(active, 1)))
    write("work_items.csv", items, ["item", "created_at", "started_at", "done_at", "active_hours"])


if __name__ == "__main__":
    main(sys.argv[1])
