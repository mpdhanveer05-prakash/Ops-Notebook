#!/usr/bin/env bash
# C02-LAB19 cleanup for the PRACTICE SERVER: stop it, remove its configuration and keys, remove the lab's keys from
# asha's and tom's authorized_keys, delete accounts/group the lab created, and undo the SELinux port label.
# The machine's real sshd is never touched. Verify: bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab19
systemctl stop c02-lab19-sshd 2>/dev/null || true
systemctl reset-failed c02-lab19-sshd 2>/dev/null || true
for u in asha tom; do
  home=$(getent passwd "$u" | cut -d: -f6) || continue
  [[ -f $home/.ssh/authorized_keys ]] && sed -i '/@c02-lab19$/d' "$home/.ssh/authorized_keys"
  rm -f /tmp/c02-lab19-hello.txt
done
if [[ -f $state/created ]]; then
  while read -r item; do
    case $item in
      user:*) userdel -r "${item#user:}" 2>/dev/null || true ;;
      group:*) groupdel "${item#group:}" 2>/dev/null || true ;;
    esac
  done < <(sort -r "$state/created")          # users before the group
fi
if [[ -f $state/selinux-port ]]; then semanage port -d -t ssh_port_t -p tcp 2222 2>/dev/null || true; fi
rm -rf /etc/c02-lab19 "$state"
echo "cleanup: done"
