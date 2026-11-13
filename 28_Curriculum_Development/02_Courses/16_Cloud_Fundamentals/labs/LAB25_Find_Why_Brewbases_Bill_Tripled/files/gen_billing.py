#!/usr/bin/env python3
"""Generate the synthetic Brewbase billing export for C16-LAB25 (our own invented data).

Standard library only. Deterministic: the same seed always gives the same files.

Writes into the output directory:
  billing_export.csv      FOCUS-style daily line items, 2026-08-01 .. 2026-10-31 (invented provider "Examplecloud")
  orders_daily.csv        orders per day (flat: the bill grew, the business did not)
  .answer_key.json        the three injected causes and their amounts (used by check.sh; do not peek before you try)

Usage: python3 gen_billing.py OUTDIR
"""
import csv
import json
import random
import sys
from datetime import date, timedelta
from pathlib import Path

START, END = date(2026, 8, 1), date(2026, 10, 31)
REGION = "examplecloud-region-1"
PROD = {"env": "prod", "app": "brewbase", "owner": "platform"}
STAGING_PARTIAL = {"env": "staging", "app": "brewbase"}       # no owner tag
DEV = {"env": "dev", "app": "brewbase", "owner": "platform", "expires": "2026-12-31"}

PRICE = {  # invented unit prices, USD
    "vm": 0.10, "db": 0.30, "dbstore": 0.115 / 30, "lb": 0.025, "lbgb": 0.008,
    "nat": 0.045, "natgb": 0.045, "egress": 0.09, "obj": 0.02 / 30, "log": 0.50,
}

STAGING_START = date(2026, 10, 1)
NAT_BACKUP_START, NAT_BACKUP_GB = date(2026, 10, 6), 300.0
DEBUG_LOG_START, DEBUG_LOG_EXTRA_GB = date(2026, 10, 9), 37.0


def daterange(a, b):
    d = a
    while d <= b:
        yield d
        d += timedelta(days=1)


def build(outdir):
    rnd = random.Random(2026)
    rows = []
    inc = {"idle_staging": 0.0, "nat_backup_traffic": 0.0, "debug_logging": 0.0}

    def add(d, service, usage, rid, rname, qty, unit, price, tags, cause=None):
        cost = round(qty * price, 4)
        rows.append({
            "BillingPeriodStart": d.replace(day=1).isoformat(), "ChargePeriodStart": d.isoformat(),
            "ServiceName": service, "UsageType": usage, "ResourceId": rid, "ResourceName": rname,
            "RegionName": REGION, "ConsumedQuantity": round(qty, 3), "ConsumedUnit": unit,
            "ListUnitPrice": price, "BilledCost": cost,
            "Tags": json.dumps(tags, separators=(",", ":")) if tags else "{}",
        })
        return cost

    for d in daterange(START, END):
        wk = 1.15 if d.weekday() >= 5 else 1.0          # weekend peak for a coffee chain
        jitter = lambda: rnd.uniform(0.95, 1.05)
        # production
        for i in (1, 2):
            add(d, "Compute", "VM-Hours", f"res-vm-prod-{i}", f"vm-prod-{i}", 24, "Hours", PRICE["vm"], PROD)
        add(d, "Database", "DB-Instance-Hours", "res-db-prod", "db-prod", 24, "Hours", PRICE["db"], PROD)
        add(d, "Database", "DB-Storage-GB-Month", "res-db-prod", "db-prod", 100, "GB-Day", PRICE["dbstore"], PROD)
        add(d, "Load Balancing", "LB-Hours", "res-lb-prod", "lb-prod", 24, "Hours", PRICE["lb"], PROD)
        add(d, "Load Balancing", "LB-Data-GB", "res-lb-prod", "lb-prod", 40 * wk * jitter(), "GB", PRICE["lbgb"], PROD)
        add(d, "Networking", "NAT-Hours", "res-nat-prod", "nat-prod", 24, "Hours", PRICE["nat"], PROD)
        nat_gb = 6 * jitter()
        add(d, "Networking", "NAT-Data-Processed-GB", "res-nat-prod", "nat-prod", nat_gb, "GB", PRICE["natgb"], PROD)
        if d >= NAT_BACKUP_START:
            extra = NAT_BACKUP_GB * jitter()
            inc["nat_backup_traffic"] += add(d, "Networking", "NAT-Data-Processed-GB", "res-nat-prod", "nat-prod",
                                             extra, "GB", PRICE["natgb"], PROD)
        add(d, "Networking", "Internet-Egress-GB", "res-lb-prod", "lb-prod", 3.3 * wk * jitter(), "GB", PRICE["egress"], PROD)
        add(d, "Storage", "Object-Storage-GB-Month", "res-bucket-backups", "brewbase-backups",
            200 + (d - START).days * 1.2, "GB-Day", PRICE["obj"], PROD)
        add(d, "Monitoring", "Log-Ingestion-GB", "res-logs-prod", "logs-prod", 8 * wk * jitter(), "GB", PRICE["log"], PROD)
        if d >= DEBUG_LOG_START:
            extra = DEBUG_LOG_EXTRA_GB * wk * jitter()
            inc["debug_logging"] += add(d, "Monitoring", "Log-Ingestion-GB", "res-logs-prod", "logs-prod",
                                        extra, "GB", PRICE["log"], PROD)
        # small constant dev environment (a distractor: present in all three months)
        add(d, "Compute", "VM-Hours", "res-vm-dev-1", "dev-vm-1", 10, "Hours", PRICE["vm"], DEV)
        # idle staging environment, from 1 October: fixed meters only, almost no traffic, tags incomplete
        if d >= STAGING_START:
            s = 0.0
            for i in (1, 2, 3):
                s += add(d, "Compute", "VM-Hours", f"res-vm-stg-{i}", f"stg-vm-{i}", 24, "Hours", PRICE["vm"], STAGING_PARTIAL)
            s += add(d, "Database", "DB-Instance-Hours", "res-db-stg", "stg-db", 24, "Hours", PRICE["db"], STAGING_PARTIAL)
            s += add(d, "Database", "DB-Storage-GB-Month", "res-db-stg", "stg-db", 100, "GB-Day", PRICE["dbstore"], STAGING_PARTIAL)
            s += add(d, "Load Balancing", "LB-Hours", "res-lb-stg", "stg-lb", 24, "Hours", PRICE["lb"], None)
            s += add(d, "Load Balancing", "LB-Data-GB", "res-lb-stg", "stg-lb", 0.05, "GB", PRICE["lbgb"], None)
            s += add(d, "Networking", "NAT-Hours", "res-nat-stg", "stg-nat", 24, "Hours", PRICE["nat"], None)
            s += add(d, "Networking", "NAT-Data-Processed-GB", "res-nat-stg", "stg-nat", 0.2, "GB", PRICE["natgb"], None)
            inc["idle_staging"] += s

    out = Path(outdir)
    out.mkdir(parents=True, exist_ok=True)
    with open(out / "billing_export.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    rnd2 = random.Random(77)
    with open(out / "orders_daily.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["date", "orders"])
        for d in daterange(START, END):
            base = 5200 if d.weekday() >= 5 else 4800
            w.writerow([d.isoformat(), int(base * rnd2.uniform(0.95, 1.05))])
    total_by_month = {}
    for r in rows:
        total_by_month[r["BillingPeriodStart"][:7]] = total_by_month.get(r["BillingPeriodStart"][:7], 0) + r["BilledCost"]
    key = {
        "note": "Amounts are the cost injected into October 2026 for each cause (USD, synthetic data).",
        "causes": {k: round(v, 2) for k, v in inc.items()},
        "monthly_totals": {k: round(v, 2) for k, v in sorted(total_by_month.items())},
        "tolerance_pct": 5,
    }
    (out / ".answer_key.json").write_text(json.dumps(key, indent=2) + "\n", encoding="utf-8")
    return key


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    k = build(sys.argv[1])
    print(json.dumps(k, indent=2))
