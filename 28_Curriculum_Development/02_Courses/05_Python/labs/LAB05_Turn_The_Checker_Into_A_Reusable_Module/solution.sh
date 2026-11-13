#!/usr/bin/env bash
# C05-LAB05 reference solution: checks.py (library), check_host.py and check_ports.py (thin scripts).
set -euo pipefail
work="$HOME/c05-lab05"
mkdir -p "$work"
cat > "$work/checks.py" <<'PYEOF'
"""Reusable host checks for Brewbase operations scripts.

Every check returns a (status, message) pair: status 0 OK, 1 WARNING, 2 CRITICAL.
Importing this module has no side effects.
"""
import os
import shutil
import socket

OK, WARNING, CRITICAL = 0, 1, 2
LABELS = ("OK", "WARNING", "CRITICAL")


def classify(value: float, warn: float, crit: float) -> int:
    """Return OK, WARNING or CRITICAL for a value where higher is worse."""
    if value >= crit:
        return CRITICAL
    if value >= warn:
        return WARNING
    return OK


def disk_percent(mount: str) -> float:
    """Percentage of the filesystem at mount that is used."""
    usage = shutil.disk_usage(mount)
    return usage.used / usage.total * 100


def check_disk(mount: str, warn: float = 80, crit: float = 90) -> tuple[int, str]:
    """Check one mount point against percentage thresholds."""
    pct = disk_percent(mount)
    return classify(pct, warn, crit), f"disk {mount} {pct:.0f}%"


def check_load(warn: float = 4, crit: float = 8) -> tuple[int, str]:
    """Check the one-minute load average (Linux and macOS only)."""
    load1 = os.getloadavg()[0]
    return classify(load1, warn, crit), f"load {load1:.2f}"


def check_tcp(host: str, port: int, timeout: float = 2.0) -> tuple[int, str]:
    """CRITICAL unless a TCP connection to host:port succeeds within timeout seconds."""
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return OK, f"tcp {host}:{port} open"
    except OSError as exc:
        return CRITICAL, f"tcp {host}:{port} {exc.__class__.__name__}"


def summarise(results: list[tuple[int, str]]) -> tuple[int, str]:
    """Combine results: the worst status wins; the message lists every result."""
    worst = max((status for status, _ in results), default=OK)
    return worst, f"{LABELS[worst]} - " + "; ".join(message for _, message in results)
PYEOF
cat > "$work/check_host.py" <<'PYEOF'
#!/usr/bin/env python3
"""Check disks and load. Usage: check_host.py [MOUNT ...]   Exit 0 OK, 1 WARNING, 2 CRITICAL."""
import os
import sys

import checks


def main(argv: list[str]) -> int:
    mounts = argv or ["/"]
    warn = float(os.environ.get("DISK_WARN", "80"))
    crit = float(os.environ.get("DISK_CRIT", "90"))
    results = [checks.check_disk(m, warn, crit) for m in mounts]
    results.append(checks.check_load(float(os.environ.get("LOAD_WARN", "4")),
                                     float(os.environ.get("LOAD_CRIT", "8"))))
    status, message = checks.summarise(results)
    print(message)
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
PYEOF
cat > "$work/check_ports.py" <<'PYEOF'
#!/usr/bin/env python3
"""Check that TCP ports answer. Usage: check_ports.py TARGETS_FILE   (lines of host:port)."""
import sys

import checks


def read_targets(path: str) -> list[tuple[str, int]]:
    """Return (host, port) pairs from a file, skipping blank lines and # comments."""
    targets = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            host, _, port = line.rpartition(":")
            targets.append((host, int(port)))
    return targets


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: check_ports.py TARGETS_FILE", file=sys.stderr)
        return 3
    results = [checks.check_tcp(host, port, timeout=1.0) for host, port in read_targets(argv[0])]
    status, message = checks.summarise(results)
    print(message)
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
PYEOF
chmod +x "$work/check_host.py" "$work/check_ports.py"
echo "Wrote checks.py, check_host.py and check_ports.py in $work"
