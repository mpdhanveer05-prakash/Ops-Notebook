#!/usr/bin/env python3
"""The C05-LAB03 checker as one long script. Refactor it into checks.py + a thin check_host.py."""
import os
import shutil
import sys

disk_warn = float(os.environ.get("DISK_WARN", "80"))
disk_crit = float(os.environ.get("DISK_CRIT", "90"))
load_warn = float(os.environ.get("LOAD_WARN", "4"))
load_crit = float(os.environ.get("LOAD_CRIT", "8"))
mounts = sys.argv[1:] or ["/"]

status = 0
problems = []
for mount in mounts:
    usage = shutil.disk_usage(mount)
    pct = usage.used / usage.total * 100
    if pct >= disk_crit:
        status = 2
        problems.append(f"disk {mount} {pct:.0f}% >= {disk_crit:.0f}%")
    elif pct >= disk_warn:
        status = max(status, 1)
        problems.append(f"disk {mount} {pct:.0f}% >= {disk_warn:.0f}%")

load1 = os.getloadavg()[0]
if load1 >= load_crit:
    status = 2
    problems.append(f"load {load1:.2f} >= {load_crit:g}")
elif load1 >= load_warn:
    status = max(status, 1)
    problems.append(f"load {load1:.2f} >= {load_warn:g}")

label = ["OK", "WARNING", "CRITICAL"][status]
print(f"{label} - " + ("; ".join(problems) if problems else f"load {load1:.2f}"))
sys.exit(status)
