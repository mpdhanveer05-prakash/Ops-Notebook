#!/usr/bin/env python3
"""C06-LAB12 reference report, computed independently of awk.
Usage: python3 reference.py app.log prices.csv orders.csv  -> report on stdout
"""
import csv
import sys

n, total, mx, slow = {}, {}, {}, {}
with open(sys.argv[1], encoding="utf-8") as f:
    for line in f:
        kv = dict(p.split("=", 1) for p in line.split()[3:] if "=" in p)
        if not {"method", "path", "latency_ms"} <= kv.keys():
            continue
        ep, ms = f'{kv["method"]} {kv["path"]}', int(kv["latency_ms"])
        n[ep] = n.get(ep, 0) + 1
        total[ep] = total.get(ep, 0) + ms
        mx[ep] = max(mx.get(ep, 0), ms)
        slow[ep] = slow.get(ep, 0) + (ms > 500)
print("== latency by endpoint")
print("endpoint count avg_ms max_ms over_500ms")
for ep in sorted(n, key=lambda s: s.encode()):
    print(f"{ep} {n[ep]} {total[ep] / n[ep]:.1f} {mx[ep]} {100 * slow[ep] / n[ep]:.1f}%")

price = {r["item"]: int(r["price_cents"]) for r in csv.DictReader(open(sys.argv[2], encoding="utf-8"))}
qty, cents = {}, {}
for r in csv.DictReader(open(sys.argv[3], encoding="utf-8")):
    if r["status"] == "paid" and r["item"] in price:
        qty[r["item"]] = qty.get(r["item"], 0) + int(r["qty"])
        cents[r["item"]] = cents.get(r["item"], 0) + int(r["qty"]) * price[r["item"]]
print("== revenue by item (paid orders)")
print("item qty revenue")
for item in sorted(qty, key=lambda i: (-cents[i], i)):
    print(f"{item} {qty[item]} {cents[item] / 100:.2f}")
