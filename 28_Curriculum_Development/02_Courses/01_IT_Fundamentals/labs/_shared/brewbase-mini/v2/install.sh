#!/usr/bin/env bash
# Install brewbase-mini v2 as a systemd service on Ubuntu 24.04 (course C01, lesson L18).
# Usage: sudo bash install.sh
# Running it again reinstalls from scratch: a fresh database, settings and data disk (all orders are lost).
#
# What it creates:
#   user and group       brewbase (a system account that cannot log in; the service runs as it)
#   /opt/brewbase-mini/  the program (brewbase_mini_v2.py) and the client (brewbase_client.py)
#   /etc/brewbase-mini/brewbase.env               settings: address, port, database path
#   /var/lib/brewbase-mini.img                    a 16 MB disk image, the service's own small "data disk"
#   /var/lib/brewbase-mini/                       where that data disk is mounted (fstab entry added)
#   /var/lib/brewbase-mini/brewbase.db            the SQLite database with the sample menu
#   /etc/systemd/system/brewbase-mini.service     the unit file; the service is enabled and started
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
app=/opt/brewbase-mini
conf=/etc/brewbase-mini
data=/var/lib/brewbase-mini
img=/var/lib/brewbase-mini.img
unit=/etc/systemd/system/brewbase-mini.service

[[ $EUID -eq 0 ]] || { echo "ERROR: run me with sudo: sudo bash $0" >&2; exit 1; }
command -v python3 >/dev/null || { echo "ERROR: python3 not found" >&2; exit 1; }
python3 -c 'import sqlite3' || { echo "ERROR: Python's sqlite3 module is missing" >&2; exit 1; }
for f in brewbase_mini_v2.py brewbase-mini.service brewbase.env ../v1/brewbase_client.py; do
  [[ -f "$here/$f" ]] || { echo "ERROR: $here/$f is missing; copy the whole brewbase-mini folder" >&2; exit 1; }
done

echo "== 1/6 stop any earlier installation (and undo a network fault left by break.sh)"
systemctl stop brewbase-mini 2>/dev/null || true
if command -v nmcli >/dev/null 2>&1 && [[ $(nmcli networking 2>/dev/null) == disabled ]]; then nmcli networking on; fi
rm -f /root/brewbase-mini-faults.txt
mountpoint -q "$data" && umount "$data"
rm -f "$img"

echo "== 2/6 service account 'brewbase'"
id brewbase >/dev/null 2>&1 || useradd --system --user-group --no-create-home --shell /usr/sbin/nologin brewbase

echo "== 3/6 program files in $app"
install -d -m 755 "$app"
install -m 755 "$here/brewbase_mini_v2.py" "$app/brewbase_mini_v2.py"
install -m 755 "$here/../v1/brewbase_client.py" "$app/brewbase_client.py"

echo "== 4/6 data disk: $img mounted on $data"
truncate -s 16M "$img"
mkfs.ext4 -q -F -m 0 -L bbdata "$img"
install -d -m 755 "$data"
if ! grep -q "^$img " /etc/fstab; then
  printf '# brewbase-mini data disk (C01 course lab; uninstall.sh removes these two lines)\n%s %s ext4 loop,nofail 0 0\n' \
    "$img" "$data" >>/etc/fstab
fi
systemctl daemon-reload            # let systemd notice the new fstab line
mount "$data"
chown brewbase:brewbase "$data"
chmod 755 "$data"

echo "== 5/6 settings and database"
install -d -m 755 "$conf"
install -m 644 "$here/brewbase.env" "$conf/brewbase.env"
set -a; source "$conf/brewbase.env"; set +a
python3 "$app/brewbase_mini_v2.py" --init-db
chown brewbase:brewbase "$BREWBASE_DB"
chmod 640 "$BREWBASE_DB"

echo "== 6/6 systemd service"
install -m 644 "$here/brewbase-mini.service" "$unit"
systemctl daemon-reload
systemctl enable --now brewbase-mini
for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$BREWBASE_PORT") 2>/dev/null && break; sleep 0.2; done
if BREWBASE_URL="http://127.0.0.1:$BREWBASE_PORT" python3 "$app/brewbase_client.py" health; then
  echo "brewbase-mini v2 is installed and healthy: open http://127.0.0.1:$BREWBASE_PORT/ in the VM's browser"
else
  echo "ERROR: brewbase-mini did not become healthy; see: systemctl status brewbase-mini" >&2
  exit 1
fi
