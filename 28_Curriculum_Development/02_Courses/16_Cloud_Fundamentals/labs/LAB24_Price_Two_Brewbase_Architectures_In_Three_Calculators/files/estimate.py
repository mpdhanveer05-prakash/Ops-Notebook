#!/usr/bin/env python3
"""Tiny cost-model helper for C16-LAB24 and lesson C16-L24.

It does NOT know any real prices. You give it a prices file (unit prices you copied from a
provider calculator, or the invented 'Examplecloud' prices shipped with this lab) and a design
file (what you would buy and how much), and it multiplies, adds and prints a line-item table.

Usage:
    python3 estimate.py prices.json design.json [--orders 150000]
"""
import argparse
import json
import sys

HOURS_PER_MONTH = 730  # 8760 hours / 12, the usual convention in calculators


def load(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def estimate(prices, design, orders=None):
    rows = []
    for item in design["items"]:
        key = item["price"]
        if key not in prices["unit_prices"]:
            raise SystemExit(f"unknown price key {key!r}; add it to the prices file")
        unit = prices["unit_prices"][key]
        qty = item["quantity"]
        if unit["unit"] == "hour" and item.get("always_on", True):
            qty = qty * HOURS_PER_MONTH
        cost = round(qty * unit["usd"], 2)
        rows.append({"name": item["name"], "price": key, "quantity": qty,
                     "unit": unit["unit"], "unit_usd": unit["usd"], "usd": cost,
                     "tag": item.get("cost_driver", "")})
    total = round(sum(r["usd"] for r in rows), 2)
    out = {"rows": rows, "total_usd": total}
    if orders:
        out["orders"] = orders
        out["usd_per_1000_orders"] = round(total / orders * 1000, 2)
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("prices")
    ap.add_argument("design")
    ap.add_argument("--orders", type=int, help="orders per month, for cost per 1,000 orders")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args(argv)
    res = estimate(load(a.prices), load(a.design), a.orders)
    if a.json:
        print(json.dumps(res, indent=2))
        return 0
    print(f"{'line item':34} {'quantity':>10} {'unit':>9} {'USD/unit':>9} {'USD/month':>10}")
    for r in res["rows"]:
        print(f"{r['name']:34} {r['quantity']:>10g} {r['unit']:>9} {r['unit_usd']:>9g} {r['usd']:>10.2f}")
    print(f"{'TOTAL':34} {'':>10} {'':>9} {'':>9} {res['total_usd']:>10.2f}")
    if "usd_per_1000_orders" in res:
        print(f"cost per 1,000 orders ({res['orders']} orders/month): {res['usd_per_1000_orders']:.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
