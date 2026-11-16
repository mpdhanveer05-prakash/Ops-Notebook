#!/usr/bin/env bash
# C12-LAB19 cleanup (run as root): removes the brewops account, its containers, home directory and ID ranges.
set -uo pipefail

U=brewops
[ "$(id -u)" -eq 0 ] || { echo "cleanup: run as root" >&2; exit 2; }

if id "$U" >/dev/null 2>&1; then
  UIDN="$(id -u "$U")"
  systemctl --machine="$U@.host" --user stop orders-api.service >/dev/null 2>&1 || true
  loginctl disable-linger "$U" >/dev/null 2>&1 || true
  systemctl stop "user@$UIDN.service" >/dev/null 2>&1 || true
  loginctl terminate-user "$U" >/dev/null 2>&1 || true
  userdel -r "$U" >/dev/null 2>&1 || true
fi
sed -i "/^$U:/d" /etc/subuid /etc/subgid 2>/dev/null || true
rm -rf "/home/$U" "/var/lib/systemd/linger/$U"
echo "cleanup: done (the image pulled into the removed user's storage is gone with the home directory)"
