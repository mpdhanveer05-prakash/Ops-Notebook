#!/usr/bin/env bash
# C02-LAB07 cleanup: remove /srv/brewbase-shared and the accounts and group that setup.sh created.
# Accounts that existed before the lab are left alone. Verify with: sudo bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab07
rm -rf /srv/brewbase-shared
if [[ -f $state/created ]]; then
  while read -r item; do
    case $item in
      user:*) userdel -r "${item#user:}" 2>/dev/null || true ;;
    esac
  done < "$state/created"
  if grep -qx group:ops "$state/created"; then groupdel ops 2>/dev/null || true; fi
fi
rm -rf "$state"
echo "cleanup: done"
