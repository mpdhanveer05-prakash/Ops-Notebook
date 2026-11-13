#!/usr/bin/env python3
"""Checks the C16-LAB06 decision record and measurements. Usage: check_adr.py ADR_FILE MEASUREMENTS_CSV
Prints PASS/FAIL lines; exit 1 on any FAIL. It checks structure, not whether your decision is wise."""
import csv
import re
import sys

COMPONENTS = ["web", "orders-api", "inventory-api", "worker", "postgres", "cache", "queue"]
MODELS = "vm|container|kubernetes|function|managed"
HEADINGS = ["Context", "Decision", "Alternatives", "Consequences"]
TOPICS = {"scaling": r"scal", "cost shape": r"cost", "operational burden": r"operat"}


def main(adr_path, csv_path):
    fails = 0

    def ok(m):
        print("PASS " + m)

    def bad(m):
        nonlocal fails
        fails += 1
        print("FAIL " + m)

    try:
        rows = list(csv.DictReader(open(csv_path, encoding="utf-8")))
    except OSError:
        rows = []
    by = {r["runtime"]: r for r in rows}
    p = by.get("process")
    try:
        if p and float(p["start_seconds"]) > 0:
            ok(f"process measurement recorded (start {p['start_seconds']} s, memory {p['memory_mb']} MB)")
        else:
            bad("no process measurement in " + csv_path)
    except (ValueError, KeyError):
        bad("process row in the CSV is not numeric")
    c = by.get("container")
    if c:
        ok(f"container measurement recorded (start {c['start_seconds']} s, memory {c['memory_mb']} MB)")
    else:
        print("SKIP no container measurement (needs Docker; optional for this check)")

    try:
        text = open(adr_path, encoding="utf-8").read()
    except OSError:
        bad("ADR file not found: " + adr_path)
        return 1
    for h in HEADINGS:
        if re.search(rf"^##\s+{h}", text, re.M | re.I):
            ok(f"ADR has a '{h}' section")
        else:
            bad(f"ADR lacks a '## {h}' section")
    missing = []
    for comp in COMPONENTS:
        found = False
        for line in text.splitlines():
            cells = [x.strip() for x in line.strip().strip("|").split("|")]
            if line.strip().startswith("|") and len(cells) >= 2 and cells[0].strip("`").lower() == comp \
                    and re.search(MODELS, cells[1], re.I):
                found = True
        if not found:
            missing.append(comp)
    if missing:
        bad("components without a compute model in the decision table: " + ", ".join(missing))
    else:
        ok("every Brewbase component has a compute model in the decision table")
    for name, rx in TOPICS.items():
        if re.search(rx, text, re.I):
            ok(f"ADR discusses {name}")
        else:
            bad(f"ADR does not discuss {name}")
    if re.search(r"\d+(\.\d+)?\s*(s\b|seconds|MB|MiB)", text):
        ok("ADR cites measured numbers")
    else:
        bad("ADR does not cite any measured number (seconds or MB)")
    return 1 if fails else 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2]))
