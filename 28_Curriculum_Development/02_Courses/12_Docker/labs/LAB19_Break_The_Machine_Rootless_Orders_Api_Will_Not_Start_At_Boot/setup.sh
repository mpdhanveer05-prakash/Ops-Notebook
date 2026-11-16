#!/usr/bin/env bash
# C12-LAB19 setup (run as root on a DISPOSABLE Rocky Linux 9 VM): creates the account "brewops" and a rootless
# Quadlet unit for orders-api with four seeded faults. Not run on a real VM yet.
set -euo pipefail

U=brewops
HERE="$(cd "$(dirname "$0")" && pwd)"
[ "$(id -u)" -eq 0 ] || { echo "setup: run as root (sudo bash setup.sh)" >&2; exit 2; }

if ! command -v podman >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then dnf install -y podman curl; else apt-get install -y podman curl; fi
fi

# a clean account every time
if id "$U" >/dev/null 2>&1; then
  loginctl disable-linger "$U" >/dev/null 2>&1 || true
  systemctl stop "user@$(id -u "$U").service" >/dev/null 2>&1 || true
  userdel -r "$U" >/dev/null 2>&1 || true
fi
useradd -m -s /bin/bash "$U"
UIDN="$(id -u "$U")"

# fault 1: no subordinate UID/GID range (useradd normally adds one, so remove it)
sed -i "/^$U:/d" /etc/subuid /etc/subgid

# fault 4: lingering disabled, and no user manager running
loginctl disable-linger "$U" >/dev/null 2>&1 || true
systemctl stop "user@$UIDN.service" >/dev/null 2>&1 || true

# the content the "API" serves: /healthz is a file in a bind-mounted directory
install -d -o "$U" -g "$U" -m 755 "/home/$U/orders-data"
echo ok > "/home/$U/orders-data/healthz"
chown "$U:$U" "/home/$U/orders-data/healthz"

# faults 2 (host port 80) and 3 (no :Z label on the bind mount) live in the unit file
install -d -o "$U" -g "$U" -m 755 "/home/$U/.config" "/home/$U/.config/containers" "/home/$U/.config/containers/systemd"
install -o "$U" -g "$U" -m 644 "$HERE/files/orders-api.container.broken" "/home/$U/.config/containers/systemd/orders-api.container"

echo "setup: done. Account $U (uid $UIDN) has a broken rootless orders-api unit."
echo "setup: SELinux mode: $(getenforce 2>/dev/null || echo 'not installed')"
echo "setup: log in as $U (sudo machinectl shell $U@ or ssh) and diagnose. Start with: systemctl --user daemon-reload"
