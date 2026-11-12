#!/usr/bin/env bash
# C02-LAB06 cleanup: removes the sudo rule and the accounts and groups this lab created
# (never names that existed before setup.sh ran). Re-runs itself with sudo.
set -euo pipefail
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$@"; fi
STATE=/var/lib/c02-lab06
rm -f /etc/sudoers.d/brewbase-ops
if [[ -f $STATE/created ]]; then
  for u in asha ravi lena tom brewbase; do
    if grep -x "$u" "$STATE/created" >/dev/null && id "$u" >/dev/null 2>&1; then
      pkill -u "$u" || true
      userdel -r "$u" 2>/dev/null || userdel "$u" || true
      echo "removed user $u"
    fi
  done
  for g in ops dev; do
    if grep -x "$g" "$STATE/created" >/dev/null && getent group "$g" >/dev/null; then groupdel "$g"; echo "removed group $g"; fi
  done
fi
rm -f /root/c02-lab06-initial-passwords.txt
rm -rf "$STATE"
echo "cleanup done"
