#!/usr/bin/env bash
# C05-LAB21 cleanup: remove the job, units, secrets, state and the brewops user (run with sudo).
set -uo pipefail
if [[ $EUID -ne 0 ]]; then echo "run with sudo: sudo bash cleanup.sh" >&2; exit 1; fi
systemctl disable --now brewops-report.timer >/dev/null 2>&1 || true
systemctl stop brewops-report.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/brewops-report.service /etc/systemd/system/brewops-report.timer
systemctl daemon-reload
rm -rf /opt/brewops /etc/brewops /var/lib/brewops /run/brewops
if id brewops >/dev/null 2>&1; then userdel brewops; fi
echo "cleaned up"
