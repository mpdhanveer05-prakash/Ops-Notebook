#!/usr/bin/env python3
"""C06-LAB15 expected outputs, computed without jq.
Usage: python3 expected.py API_DIR SAMPLES_DIR OUTDIR SKU LEVEL
Writes low-stock.tsv, orders-by-status.csv, unowned-instances.txt, pods-not-running.txt and
inventory-updated.json into OUTDIR in the formats the lab README specifies.
"""
import json
import os
import sys
from itertools import groupby

api, samples, out, sku, level = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5])
inv = json.load(open(os.path.join(api, "inventory.json"), encoding="utf-8"))
orders = json.load(open(os.path.join(api, "orders.json"), encoding="utf-8"))
ec2 = json.load(open(os.path.join(samples, "ec2-describe-instances.json"), encoding="utf-8"))
pods = json.load(open(os.path.join(samples, "kubectl-get-pods.json"), encoding="utf-8"))


def write(name, lines):
    with open(os.path.join(out, name), "w", encoding="utf-8", newline="\n") as f:
        f.write("".join(line + "\n" for line in lines))


low = sorted((i for i in inv["items"] if i["stock"] < i["reorder_level"]), key=lambda i: i["sku"])
write("low-stock.tsv", [f'{i["sku"]}\t{i["name"]}\t{i["stock"]}\t{i["reorder_level"]}' for i in low])

rows = ['"status","count","total_cents"']
for status, group in groupby(sorted(orders, key=lambda o: o["status"]), key=lambda o: o["status"]):
    g = list(group)
    rows.append(f'"{status}",{len(g)},{sum(o["total_cents"] for o in g)}')
write("orders-by-status.csv", rows)

write("unowned-instances.txt", [i["InstanceId"] for r in ec2["Reservations"] for i in r["Instances"]
                                 if not any(t["Key"] == "owner" for t in i.get("Tags", []))])
write("pods-not-running.txt", [f'{p["metadata"]["name"]} {p["status"]["phase"]}' for p in pods["items"]
                                if p["status"]["phase"] != "Running"])

for item in inv["items"]:
    if item["sku"] == sku:
        item["reorder_level"] = level
json.dump(inv, open(os.path.join(out, "inventory-updated.json"), "w", encoding="utf-8"))
