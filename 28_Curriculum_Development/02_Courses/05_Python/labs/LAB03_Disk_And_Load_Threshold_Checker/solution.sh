#!/usr/bin/env bash
# C05-LAB03 reference solution: writes ~/c05-lab03/check_host.py.
set -euo pipefail
work="$HOME/c05-lab03"
mkdir -p "$work"
cat > "$work/check_host.py" <<'PYEOF'
#!/usr/bin/env python3
"""Check disk usage and load against thresholds; exit 0 OK, 1 WARNING, 2 CRITICAL.

Usage: check_host.py [MOUNT ...]          (default: /)
Thresholds (environment): DISK_WARN=80 DISK_CRIT=90 LOAD_WARN=4 LOAD_CRIT=8
Fakes for testing:        FAKE_DISK="/=45,/var=93"  FAKE_LOAD="0.7"
"""
import os
import shutil
import sys

disk_warn = float(os.environ.get("DISK_WARN", "80"))
disk_crit = float(os.environ.get("DISK_CRIT", "90"))
load_warn = float(os.environ.get("LOAD_WARN", "4"))
load_crit = float(os.environ.get("LOAD_CRIT", "8"))
mounts = sys.argv[1:] or ["/"]

fake_disk = os.environ.get("FAKE_DISK", "")
fake_load = os.environ.get("FAKE_LOAD", "")

# Collect (name, value) pairs for disks.
disk_values = []
if fake_disk:
    for item in fake_disk.split(","):
        name, _, pct = item.partition("=")
        disk_values.append((name, float(pct)))
else:
    for mount in mounts:
        usage = shutil.disk_usage(mount)
        disk_values.append((mount, usage.used / usage.total * 100))

load1 = float(fake_load) if fake_load else os.getloadavg()[0]

status = 0
problems = []
for name, pct in disk_values:
    if pct >= disk_crit:
        status = 2
        problems.append(f"disk {name} {pct:.0f}% >= {disk_crit:.0f}%")
    elif pct >= disk_warn:
        status = max(status, 1)
        problems.append(f"disk {name} {pct:.0f}% >= {disk_warn:.0f}%")

if load1 >= load_crit:
    status = 2
    problems.append(f"load {load1:.2f} >= {load_crit:g}")
elif load1 >= load_warn:
    status = max(status, 1)
    problems.append(f"load {load1:.2f} >= {load_warn:g}")

label = ["OK", "WARNING", "CRITICAL"][status]
if problems:
    print(f"{label} - " + "; ".join(problems))
else:
    summary = ", ".join(f"{name} {pct:.0f}%" for name, pct in disk_values)
    print(f"OK - disk {summary}; load {load1:.2f}")
sys.exit(status)
PYEOF
chmod +x "$work/check_host.py"
echo "Wrote $work/check_host.py"
