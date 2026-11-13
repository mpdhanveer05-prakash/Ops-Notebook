#!/usr/bin/env python3
"""Check a CIDR plan CSV (columns: env,zone,role,cidr) for C16-LAB08.

Rules:
  - each environment has exactly one row with role "vpc" (its address block) and at least 3 zones
  - each zone has a "public", "app" and "data" subnet inside that environment's block
  - no two networks overlap, except a subnet inside its own environment block
  - no network overlaps the on-premises ranges given with --onprem (default 192.168.0.0/16 and 10.0.0.0/16)
  - every subnet has room for hosts after the provider's reserved addresses (default 5 reserved): at least /28
  - at least 50 percent of each environment block stays unallocated, for growth
Usage: cidrcheck.py plan.csv [--onprem CIDR ...]
"""
import argparse
import csv
import ipaddress
import sys

ROLES = {"public", "app", "data"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("plan")
    ap.add_argument("--onprem", nargs="*", default=["192.168.0.0/16", "10.0.0.0/16"])
    a = ap.parse_args()
    fails = []
    rows = []
    with open(a.plan, newline="", encoding="utf-8") as fh:
        for r in csv.DictReader(fh):
            try:
                r["net"] = ipaddress.ip_network(r["cidr"].strip(), strict=True)
            except ValueError as exc:
                fails.append(f"bad CIDR in row {r}: {exc}")
                continue
            rows.append(r)
    envs = {}
    for r in rows:
        envs.setdefault(r["env"], {"vpc": [], "subnets": []})
        envs[r["env"]]["vpc" if r["role"] == "vpc" else "subnets"].append(r)
    if len(envs) < 3:
        fails.append(f"expected at least 3 environments, found {len(envs)}")
    onprem = [ipaddress.ip_network(x) for x in a.onprem]
    blocks = []
    for env, d in sorted(envs.items()):
        if len(d["vpc"]) != 1:
            fails.append(f"{env}: needs exactly one vpc row, found {len(d['vpc'])}")
            continue
        block = d["vpc"][0]["net"]
        blocks.append((env, block))
        for o in onprem:
            if block.overlaps(o):
                fails.append(f"{env}: block {block} overlaps on-premises range {o}")
        zones = {s["zone"] for s in d["subnets"]}
        if len(zones) < 3:
            fails.append(f"{env}: subnets in only {len(zones)} zone(s); need 3")
        for z in sorted(zones):
            have = {s["role"] for s in d["subnets"] if s["zone"] == z}
            if not ROLES <= have:
                fails.append(f"{env}/{z}: missing role(s) {sorted(ROLES - have)}")
        used = 0
        for s in d["subnets"]:
            n = s["net"]
            if not n.subnet_of(block):
                fails.append(f"{env}/{s['zone']}/{s['role']}: {n} is outside the block {block}")
            if n.prefixlen > 28:
                fails.append(f"{env}/{s['zone']}/{s['role']}: {n} is smaller than /28")
            used += n.num_addresses
        for i, s1 in enumerate(d["subnets"]):
            for s2 in d["subnets"][i + 1:]:
                if s1["net"].overlaps(s2["net"]):
                    fails.append(f"{env}: {s1['net']} overlaps {s2['net']}")
        if used > block.num_addresses * 0.5:
            fails.append(f"{env}: {used} of {block.num_addresses} addresses allocated; keep at least 50 percent free")
    for i, (e1, b1) in enumerate(blocks):
        for e2, b2 in blocks[i + 1:]:
            if b1.overlaps(b2):
                fails.append(f"environment blocks overlap: {e1} {b1} and {e2} {b2}")
    if fails:
        for f in fails:
            print("FAIL " + f)
        return 1
    print(f"PASS plan is valid: {len(envs)} environments, {sum(len(d['subnets']) for d in envs.values())} subnets, no overlaps, growth space kept")
    return 0


if __name__ == "__main__":
    sys.exit(main())
