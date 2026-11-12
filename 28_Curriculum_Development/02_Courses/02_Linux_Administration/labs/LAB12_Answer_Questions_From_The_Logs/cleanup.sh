#!/usr/bin/env bash
# C02-LAB12 cleanup: remove the synthetic journal, the logrotate policy, the journald drop-in and anything else
# the lab created. /var/log/journal is kept if it existed before setup.sh ran (it does on a default Ubuntu 24.04).
# Verify with: sudo bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab12
existed() { [[ -f $state/before ]] && grep -qx "$1" "$state/before"; }

rm -f /etc/logrotate.d/brewbase /etc/systemd/journald.conf.d/50-c02-persistent.conf
rmdir /etc/systemd/journald.conf.d 2>/dev/null || true
if ! existed /var/log/journal; then
  # Back to the distribution default (volatile when the directory does not exist).
  rm -rf /var/log/journal
fi
systemctl restart systemd-journald
if existed /var/log/brewbase; then
  rm -f /var/log/brewbase/menu.log* /var/log/brewbase/access.log* /var/log/brewbase/orders.log.*
else
  rm -rf /var/log/brewbase
fi
if ! existed user:brewbase; then userdel brewbase 2>/dev/null || true; fi
if ! existed journal-remote; then
  if command -v apt-get >/dev/null; then apt-get purge -y -q systemd-journal-remote; else dnf remove -y -q systemd-journal-remote; fi
fi
rm -rf "$state" "$here/answers.txt"
echo "cleanup: done"
