#!/usr/bin/env bash
# C05-LAB21 reference solution: fix the faults, add locking and --dry-run, enable the timer.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ $EUID -ne 0 ]]; then echo "run with sudo: sudo bash solution.sh" >&2; exit 1; fi
install -m 0755 "$here/files/solution/nightly_report.py" /opt/brewops/bin/nightly_report.py
install -m 0644 "$here/files/solution/brewops-report.service" /etc/systemd/system/brewops-report.service
chown brewops:brewops /etc/brewops/token
chmod 0600 /etc/brewops/token
systemctl daemon-reload
systemctl enable --now brewops-report.timer
systemctl start brewops-report.service
echo "solution applied"
