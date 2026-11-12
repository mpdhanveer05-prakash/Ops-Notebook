#!/usr/bin/env bash
# C06-LAB18 cleanup: remove the timers and services, linger and the user timer, and everything setup.sh
# created (recorded in /var/lib/c06-lab18). Journal records stay until normal retention removes them.
#   sudo bash cleanup.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c06-lab18
u=/etc/systemd/system

systemctl disable --now bb-health.timer bb-nightly.timer 2>/dev/null || true
systemctl stop bb-health.service bb-nightly.service 2>/dev/null || true
rm -f "$u"/bb-health.{service,timer} "$u"/bb-nightly.{service,timer}
rm -f /var/lib/systemd/timers/stamp-bb-nightly.timer
systemctl daemon-reload
systemctl reset-failed 'bb-*' 2>/dev/null || true

if id brewops >/dev/null 2>&1; then
  loginctl disable-linger brewops 2>/dev/null || true
  rm -rf /home/brewops/.config/systemd/user/bb-weekly.* /home/brewops/.config/systemd/user/timers.target.wants/bb-weekly.timer
  if [[ -e $state/created-brewops ]]; then
    loginctl terminate-user brewops 2>/dev/null || true
    for _ in $(seq 1 20); do
      pgrep -u brewops >/dev/null || break
      sleep 0.5
    done
    userdel -r brewops 2>/dev/null || userdel brewops 2>/dev/null || true
  fi
fi
rm -f /var/lib/systemd/linger/brewops

rm -f /etc/cron.d/brewbase-ops /var/log/brewbase/lab18-sample.log
if [[ -e $state/started-stub ]]; then
  systemctl stop brewbase-orders 2>/dev/null || true
  systemctl reset-failed brewbase-orders 2>/dev/null || true
fi
[[ -e $state/created-logdir ]] && rm -rf /var/log/brewbase
[[ -e $state/created-opt ]] && rm -rf /opt/brewbase-ops
[[ -e $state/created-user ]] && userdel brewbase 2>/dev/null || true
rm -rf "$state"
echo "cleanup: done."
