#!/usr/bin/env bash
# C02-LAB08 cleanup: stop and remove the lab units, files and directories, and the accounts, group and package
# that setup.sh created (pre-existing ones are left alone). Verify with: sudo bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
state=/var/lib/c02-lab08

for unit in c02-lab08-ravi-report.service brewbase-reporter.service; do
  systemctl disable --now "$unit" >/dev/null 2>&1 || true
  rm -f "/etc/systemd/system/$unit"
done
systemctl daemon-reload
systemctl reset-failed c02-lab08-ravi-report.service brewbase-reporter.service 2>/dev/null || true

[[ -e /etc/brewbase-lab08/orders.env ]] && chattr -i /etc/brewbase-lab08/orders.env
rm -rf /srv/brewbase-menu /srv/brewbase-sales /var/log/brewbase-reporter /etc/brewbase-lab08 \
       /usr/local/libexec/c02-lab08 /usr/local/sbin/c02-lab08-deploy \
       /usr/share/nginx/html/brewbase /root/c02-lab08-site

if [[ -f $state/created ]]; then
  if grep -qx pkg:nginx "$state/created"; then
    systemctl disable --now nginx >/dev/null 2>&1 || true
    dnf remove -y -q nginx || true
  fi
  while read -r item; do
    case $item in user:*) userdel -r "${item#user:}" 2>/dev/null || true ;; esac
  done < "$state/created"
  if grep -qx group:reports "$state/created"; then groupdel reports 2>/dev/null || true; fi
fi
if getent group reports >/dev/null && id ravi >/dev/null 2>&1; then gpasswd -d ravi reports >/dev/null 2>&1 || true; fi
rm -rf "$state"
echo "cleanup: done"
