#!/usr/bin/env bash
# C02-LAB17 setup: install a healthy brewbase-orders, then let the server "run out of everything":
#   1. disk:   an unrotated trace log, plus a deleted log still held open, fill the filesystem of /var/log/brewbase
#   2. inodes: thousands of stale cache files exhaust the inodes of the cache volume /var/cache/brewbase
#   3. memory: a settings change makes brewbase-orders cache without limit; it is OOM-killed again and again
# Ubuntu 24.04 (ubu1) or Rocky Linux 9. Needs root: re-runs itself with sudo.
#   bash setup.sh                 the real lab: /var/log/brewbase lives on the root filesystem, which gets full
#   LAB17_SAFE=yes bash setup.sh  /var/log/brewbase gets its own 1 GiB loop-mounted filesystem instead (also CI)
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env CI="${CI:-false}" LAB17_SAFE="${LAB17_SAFE:-}" bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab17
logs=/var/log/brewbase
cache=/var/cache/brewbase
for tool in python3 curl fallocate mkfs.ext4 logrotate; do
  command -v "$tool" >/dev/null || { echo "setup.sh: $tool is missing; install it first" >&2; exit 1; }
done

echo "== 0. Reset any earlier round"
bash "$here/cleanup.sh" >/dev/null 2>&1 || true
mkdir -p "$state"
date +%s > "$state/started"

echo "== 1. Fresh, healthy brewbase-orders"
bash "$here/files/install.sh"
systemctl stop brewbase-orders

if [[ ${CI:-false} == true || ${LAB17_SAFE:-} == yes ]]; then
  echo "== 2. Safe mode: /var/log/brewbase on its own 1 GiB filesystem"
  truncate -s 1G "$state/logs.img"
  mkfs.ext4 -q -F -L bb-logs "$state/logs.img"
  mount -o loop "$state/logs.img" "$logs"
  echo safe > "$state/mode"
else
  echo "== 2. Real mode: /var/log/brewbase is on $(findmnt -no TARGET -T "$logs")"
  echo real > "$state/mode"
fi
echo "== 3. The cache volume (16 MiB, few inodes)"
truncate -s 16M "$state/cache.img"
mkfs.ext4 -q -F -N 1024 -m 0 -L bb-cache "$state/cache.img"
mkdir -p "$cache"
mount -o loop "$state/cache.img" "$cache"
chown brewbase:brewbase "$logs" "$cache"
chmod 0750 "$logs" "$cache"

echo "== 4. A request tracer someone left running"
install -m 0644 "$here/files/tracer.py" /opt/brewbase/tracer.py
cat > /etc/systemd/system/brewbase-tracer.service <<'EOF'
# brewbase-tracer.service - installed by a C02 lab script (C02-LAB17)
[Unit]
Description=Brewbase request tracer (temporary, ticket BB-2214)
[Service]
User=brewbase
ExecStart=/usr/bin/python3 /opt/brewbase/tracer.py /var/log/brewbase
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
read -r avail < <(df -B1 --output=avail "$logs" | tail -n1)
half=$(( avail / 2 / 4096 * 4096 ))
runuser -u brewbase -- touch "$logs/trace.log" "$logs/trace.log.1"
fallocate -l "$half" "$logs/trace.log.1"
systemctl enable --now brewbase-tracer.service >/dev/null 2>&1
sleep 2
rm -f "$logs/trace.log.1"                         # "cleaned up" by a colleague: space NOT freed, still open
read -r avail < <(df -B1 --output=avail "$logs" | tail -n1)
fallocate -l "$(( $(stat -c %s "$logs/trace.log") + avail ))" "$logs/trace.log"
df -h "$logs"

echo "== 5. Stale render files exhaust the cache volume's inodes"
runuser -u brewbase -- python3 - "$cache" <<'PY'
import errno, os, sys
d = os.path.join(sys.argv[1], "menu-render"); os.makedirs(d, exist_ok=True)
n = 0
while True:
    try:
        with open(os.path.join(d, f"render-{n:06d}.tmp"), "w") as fh:
            fh.write("<li>flat white</li>")
    except OSError as e:
        if e.errno in (errno.ENOSPC, errno.EDQUOT):
            break
        raise
    n += 1
print(f"created {n} stale render files")
PY
df -i "$cache"

echo "== 6. A 'performance tweak': unbounded in-memory cache"
sed -i 's/^ORDERS_CACHE_MODE=.*/ORDERS_CACHE_MODE=unbounded/' /etc/brewbase/orders.env
systemctl start brewbase-orders
echo "== Waiting 45 seconds: the service grows until the OOM killer stops it ..."
sleep 45

cat <<'EOF'

=== Ticket BB-2231 (Priority 1) =======================================================
"Orders fail intermittently and the server is slow. Sometimes the order screen says
 'cannot reach orders', sometimes 'order not saved'. Please restore service WITHOUT
 rebooting, make sure it does not happen again, and send an incident note."
=======================================================================================
Use C02-L17. When fixed, wait until the service has run 10 minutes, then: bash check.sh
EOF
