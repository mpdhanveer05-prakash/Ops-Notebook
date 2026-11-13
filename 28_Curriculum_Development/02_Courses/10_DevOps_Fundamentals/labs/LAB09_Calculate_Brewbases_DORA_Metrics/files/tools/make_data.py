#!/usr/bin/env python3
"""Generate the fictional Brewbase 90-day delivery dataset (deterministic, stdlib only).

Usage: python3 make_data.py OUTDIR
All data is invented for teaching. Re-running with the same seed gives identical files.
"""
import csv
import json
import random
import sys
from datetime import datetime, timedelta, timezone

START = datetime(2026, 8, 3, tzinfo=timezone.utc)   # a Monday
DAYS = 90
FMT = "%Y-%m-%dT%H:%M:%SZ"


def ts(d):
    return d.strftime(FMT)


# service -> deploys/week, lead-time range in hours (commit -> deploy), failure prob at week 0 and week 12,
# recovery range (minutes) at week 0 and week 12
SERVICES = {
    "orders-api":    dict(per_week=9, lead=(2, 60),    f0=0.08, f1=0.08, r0=(20, 90),   r1=(20, 90)),
    "inventory-api": dict(per_week=4, lead=(20, 150),  f0=0.03, f1=0.50, r0=(60, 150),  r1=(180, 420)),
    "web":           dict(per_week=2, lead=(100, 400), f0=0.05, f1=0.05, r0=(120, 300), r1=(120, 300)),
}


def lerp(a, b, t):
    return a + (b - a) * t


def main(out):
    rnd = random.Random(7)
    commits, prs, deploys, incidents = [], [], [], []
    n_commit = n_pr = n_dep = n_inc = 0

    def new_deploy(service, when, env, shas, planned):
        nonlocal n_dep
        n_dep += 1
        did = f"D{n_dep:04d}"
        deploys.append(dict(deploy_id=did, service=service, env=env, deployed_at=ts(when), commits=";".join(shas),
                            _planned=planned))
        return did

    def new_commits(service, when, lead_h, k):
        nonlocal n_commit, n_pr
        shas = []
        for _ in range(k):
            n_commit += 1
            n_pr += 1
            sha = f"{rnd.getrandbits(28):07x}"
            c = when - timedelta(hours=rnd.uniform(*lead_h))
            m = c + (when - c) * rnd.uniform(0.3, 0.8)
            commits.append(dict(sha=sha, service=service, authored_at=ts(c), pr=f"PR-{n_pr}"))
            prs.append(dict(pr=f"PR-{n_pr}", service=service, opened_at=ts(c + timedelta(minutes=rnd.randint(5, 60))),
                            merged_at=ts(m)))
            shas.append(sha)
        return shas

    for service, p in SERVICES.items():
        for day in range(DAYS):
            d = START + timedelta(days=day)
            if d.weekday() >= 5:
                continue
            week = day / 7.0
            t = min(week / 12.0, 1.0)
            n = 0
            expect = p["per_week"] / 5.0
            while expect > 0:
                if rnd.random() < min(expect, 1.0):
                    n += 1
                expect -= 1
            for _ in range(n):
                when = d + timedelta(hours=rnd.uniform(8, 17.5))
                shas = new_commits(service, when, p["lead"], rnd.randint(1, 3))
                did = new_deploy(service, when, "production", shas, True)
                if rnd.random() < 0.8:  # most changes pass through staging first
                    new_deploy(service, when - timedelta(hours=rnd.uniform(1, 6)), "staging", shas, True)
                if rnd.random() < lerp(p["f0"], p["f1"], t):
                    n_inc += 1
                    start = when + timedelta(minutes=rnd.randint(4, 40))
                    lo = lerp(p["r0"][0], p["r1"][0], t)
                    hi = lerp(p["r0"][1], p["r1"][1], t)
                    end = start + timedelta(minutes=rnd.uniform(lo, hi))
                    fix = ""  # about 30 percent are fixed without a deployment (restart, config change, flag off)
                    if rnd.random() < 0.7:
                        fix_shas = new_commits(service, end - timedelta(minutes=4), (0.2, 2.0), 1)
                        fix = new_deploy(service, end - timedelta(minutes=4), "production", fix_shas, False)
                    incidents.append(dict(incident_id=f"INC-{n_inc:03d}", service=service, started_at=ts(start),
                                          resolved_at=ts(end), caused_by_deploy=did, fix_deploy=fix))
    # three incidents with no deployment cause (provider outage, expired certificate, bad data import)
    for service, day, h, mins in (("orders-api", 20, 3, 45), ("web", 47, 14, 95), ("inventory-api", 71, 9, 30)):
        n_inc += 1
        s = START + timedelta(days=day, hours=h)
        incidents.append(dict(incident_id=f"INC-{n_inc:03d}", service=service, started_at=ts(s),
                              resolved_at=ts(s + timedelta(minutes=mins)), caused_by_deploy="", fix_deploy=""))
    # a handful of commits merged near the end that were never deployed (still waiting)
    for service in SERVICES:
        for _ in range(2):
            new_commits(service, START + timedelta(days=DAYS - 1, hours=rnd.uniform(9, 16)) + timedelta(hours=60), (60, 61), 1)
    # data-quality issue: the CI webhook fired twice for some deployments (identical deploy_id)
    dups = [dict(d) for d in rnd.sample([d for d in deploys if d["env"] == "production"], 5)]
    deploys.extend(dups)

    deploys.sort(key=lambda d: (d["deployed_at"], d["deploy_id"]))
    incidents.sort(key=lambda i: i["started_at"])
    commits.sort(key=lambda c: c["authored_at"])

    def write(name, rows, fields):
        with open(f"{out}/{name}", "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=fields, extrasaction="ignore", lineterminator="\n")
            w.writeheader()
            w.writerows(rows)

    write("commits.csv", commits, ["sha", "service", "authored_at", "pr"])
    write("pull_requests.csv", prs, ["pr", "service", "opened_at", "merged_at"])
    write("deployments.csv", deploys, ["deploy_id", "service", "env", "deployed_at", "commits"])
    write("incidents.csv", incidents, ["incident_id", "service", "started_at", "resolved_at", "caused_by_deploy", "fix_deploy"])
    json.dump({"window_start": ts(START), "window_end": ts(START + timedelta(days=DAYS)), "days": DAYS},
              open(f"{out}/window.json", "w"), indent=2)


if __name__ == "__main__":
    main(sys.argv[1])
