#!/usr/bin/env bash
# C06-LAB19 cleanup: remove the jobs, units, scripts, reports, linger and the bbreport account.
# Your incident-notes.md in the lab folder is kept.
#   sudo bash cleanup.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

rm -f /etc/cron.d/bb-lab19
systemctl disable --now bb-menu.timer bb-menu.service 2>/dev/null || true
rm -f /etc/systemd/system/bb-menu.service /etc/systemd/system/bb-menu.timer /var/lib/systemd/timers/stamp-bb-menu.timer
systemctl daemon-reload
systemctl reset-failed bb-menu.service 2>/dev/null || true

if id bbreport >/dev/null 2>&1; then
  loginctl disable-linger bbreport 2>/dev/null || true
  loginctl terminate-user bbreport 2>/dev/null || true
  systemctl stop "user@$(id -u bbreport).service" 2>/dev/null || true
  for _ in $(seq 1 20); do
    pgrep -u bbreport >/dev/null || break
    sleep 0.5
  done
  userdel -r bbreport 2>/dev/null || userdel bbreport 2>/dev/null || true
fi
rm -f /var/lib/systemd/linger/bbreport
rm -rf /opt/bb-lab19 /var/lib/bb-reports /var/lib/c06-lab19
rm -f /usr/local/bin/bbcount
echo "cleanup: done."
