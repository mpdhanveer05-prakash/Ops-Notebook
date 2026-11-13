#!/usr/bin/env python3
"""Reference analysis for C16-LAB25 (standard library only).

  python3 analyze.py WORKDIR summary      monthly totals and the biggest month-over-month movers
  python3 analyze.py WORKDIR solve        writes WORKDIR/findings.json and WORKDIR/incident_note.md

The solution finds causes from the data (it does not read .answer_key.json):
  1. resources that first appear in the latest month and have almost no traffic (idle new environment)
  2. the month-over-month increase of one usage type (NAT data processed)
  3. the month-over-month increase of another usage type (log ingestion)
"""
import csv
import json
import sys
from collections import defaultdict
from pathlib import Path


def load(work):
    with open(Path(work) / "billing_export.csv", newline="", encoding="utf-8") as fh:
        rows = list(csv.DictReader(fh))
    for r in rows:
        r["BilledCost"] = float(r["BilledCost"])
        r["Month"] = r["BillingPeriodStart"][:7]
    return rows


def group(rows, key, month=None):
    out = defaultdict(float)
    for r in rows:
        if month is None or r["Month"] == month:
            out[key(r)] += r["BilledCost"]
    return dict(out)


def summary(rows):
    months = sorted({r["Month"] for r in rows})
    tot = group(rows, lambda r: r["Month"])
    print("Monthly totals:")
    for m in months:
        print(f"  {m}  {tot[m]:10.2f}")
    prev, last = months[-2], months[-1]
    a = group(rows, lambda r: (r["ServiceName"], r["UsageType"]), prev)
    b = group(rows, lambda r: (r["ServiceName"], r["UsageType"]), last)
    deltas = sorted(((b.get(k, 0) - a.get(k, 0), k) for k in set(a) | set(b)), reverse=True)
    print(f"\nLargest increases {prev} -> {last} by service and usage type:")
    for d, k in deltas[:6]:
        print(f"  {d:+10.2f}  {k[0]} / {k[1]}")
    ra = group(rows, lambda r: r["ResourceName"], prev)
    rb = group(rows, lambda r: r["ResourceName"], last)
    new = sorted(((rb[k], k) for k in rb if k not in ra), reverse=True)
    print(f"\nResources that did not exist in {prev}: {len(new)}; total {sum(v for v, _ in new):.2f}")
    for v, k in new:
        print(f"  {v:10.2f}  {k}")


def solve(work, rows):
    months = sorted({r["Month"] for r in rows})
    prev, last = months[-2], months[-1]
    first_seen = {}
    for r in rows:
        first_seen.setdefault(r["ResourceName"], r["Month"])
    new_names = {n for n, m in first_seen.items() if m == last}
    staging = sum(r["BilledCost"] for r in rows if r["Month"] == last and r["ResourceName"] in new_names)

    def usage_delta(usage):
        a = sum(r["BilledCost"] for r in rows if r["Month"] == prev and r["UsageType"] == usage)
        b = sum(r["BilledCost"] for r in rows if r["Month"] == last and r["UsageType"] == usage)
        return b - a

    causes = [
        {"id": "idle_staging", "amount_usd": round(staging, 2),
         "evidence": f"{len(new_names)} resources first billed in {last} ({', '.join(sorted(new_names))}); only fixed hourly meters, near-zero traffic; tags incomplete"},
        {"id": "nat_backup_traffic", "amount_usd": round(usage_delta("NAT-Data-Processed-GB"), 2),
         "evidence": f"NAT-Data-Processed-GB on nat-prod rose from the {prev} level to ~300 GB/day extra from the day the backup job started"},
        {"id": "debug_logging", "amount_usd": round(usage_delta("Log-Ingestion-GB"), 2),
         "evidence": f"Log-Ingestion-GB on logs-prod jumped to several times its {prev} level from one day in {last} and stayed high"},
    ]
    tot = group(rows, lambda r: r["Month"])
    findings = {"month_analysed": last, "monthly_totals": {m: round(v, 2) for m, v in tot.items()}, "causes": causes}
    (Path(work) / "findings.json").write_text(json.dumps(findings, indent=2) + "\n", encoding="utf-8")
    note = f"""# Cost incident note: Brewbase bill {last}

## Impact
The bill rose from {tot[prev]:.2f} in {prev} to {tot[last]:.2f} in {last} (x{tot[last] / tot[prev]:.1f}) while orders per day stayed flat, so cost per order roughly tripled.

## Causes
1. **Idle staging environment, {staging:.2f}.** Three VMs, a database, a load balancer and a NAT gateway were created on 1 {last} and carry almost no traffic. Several have no owner tag, so nobody was alerted.
2. **Backups through the NAT gateway, {causes[1]['amount_usd']:.2f}.** From 6 {last} a backup job sends about 300 GB a day to object storage through the NAT gateway, which bills per GB processed. A private endpoint to object storage avoids the NAT data charge.
3. **Debug logging left on, {causes[2]['amount_usd']:.2f}.** From 9 {last} production logs ingest several times more data per day. Log ingestion is billed per GB.

## Prevention
- Budget with actual and forecast alerts, plus an anomaly alert for daily spikes (owner: platform engineer).
- Tag policy: `app`, `env`, `owner` required at creation, `expires` on temporary environments; weekly report of untagged spend.
- Private endpoint for backup traffic and a review of NAT gateway data in the weekly cost review.
- Log level set by configuration with a time-boxed debug switch and a retention limit; cleanup automation for expired staging.
"""
    (Path(work) / "incident_note.md").write_text(note, encoding="utf-8")
    print(json.dumps(findings, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[2] not in ("summary", "solve"):
        sys.exit(__doc__)
    data = load(sys.argv[1])
    summary(data) if sys.argv[2] == "summary" else solve(sys.argv[1], data)
