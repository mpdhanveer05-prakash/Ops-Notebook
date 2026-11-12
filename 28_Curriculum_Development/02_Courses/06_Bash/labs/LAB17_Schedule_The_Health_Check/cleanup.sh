#!/usr/bin/env bash
# C06-LAB17 cleanup: remove the cron file and everything setup.sh created (recorded in /var/lib/c06-lab17).
# Journal records stay; they age out with the journal's normal retention.
#   sudo bash cleanup.sh
# Do not run this if you continue with C06-LAB18, which converts these jobs to timers.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c06-lab17
rm -f /etc/cron.d/brewbase-ops /var/log/brewbase/lab17-sample.log
if [[ -e $state/started-stub ]]; then
  systemctl stop brewbase-orders 2>/dev/null || true
  systemctl reset-failed brewbase-orders 2>/dev/null || true
fi
[[ -e $state/created-logdir ]] && rm -rf /var/log/brewbase
[[ -e $state/created-opt ]] && rm -rf /opt/brewbase-ops
[[ -e $state/created-user ]] && userdel brewbase 2>/dev/null || true
rm -rf "$state"
echo "cleanup: done."
