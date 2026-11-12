#!/usr/bin/env bash
# C02-LAB17 reference solution: evidence first, then recover disk space, inodes and memory without rebooting,
# and add prevention (logrotate, a tmpfiles age rule for the cache, a memory limit pair). Needs root.
# Ends by watching the service for LAB17_STABLE seconds (600 by default, 60 when CI=true).
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env CI="${CI:-false}" LAB17_STABLE="${LAB17_STABLE:-}" bash "$0" "$@"

logs=/var/log/brewbase
cache=/var/cache/brewbase
envf=/etc/brewbase/orders.env
stable=${LAB17_STABLE:-600}; [[ -z ${LAB17_STABLE:-} && ${CI:-false} == true ]] && stable=60

echo "== 0. Symptoms"
curl -s -o /dev/null -w 'GET /healthz -> %{http_code}\n' --max-time 3 http://127.0.0.1:3000/healthz || true
curl -s -o /dev/null -w 'POST /orders -> %{http_code}\n' --max-time 3 -H 'Content-Type: application/json' \
     -d '{"item":"flat white"}' http://127.0.0.1:3000/orders || true
uptime

echo "== 1. Disk: which filesystem is full, and by what?"
df -h "$logs" "$cache" /
du -xsh "$logs"/* 2>/dev/null | sort -h | tail -n 5
echo "-- files that are deleted but still open (what lsof +L1 shows):"
for fd in /proc/[0-9]*/fd/*; do
  t=$(readlink "$fd" 2>/dev/null) || continue
  [[ $t == "$logs"/*' (deleted)' ]] || continue
  pid=${fd#/proc/}; pid=${pid%%/*}
  echo "pid $pid ($(cat /proc/$pid/comm)) unit $(sed -n 's#^0::.*/##p' /proc/$pid/cgroup): $t"
done
systemctl --no-pager status brewbase-tracer | head -n 4 || true
echo "fix: stop and disable the forgotten tracer (releases the deleted file), then empty its big log"
systemctl disable --now brewbase-tracer.service
truncate -s 0 "$logs/trace.log"
df -h "$logs"

echo "== 2. Inodes: which filesystem has none left, and where are they?"
df -i "$cache"
du --inodes -x "$cache" | sort -n | tail -n 3
echo "fix: delete the stale render files (temporary, regenerated on demand, not in use)"
find "$cache/menu-render" -xdev -type f -name 'render-*.tmp' -delete
df -i "$cache"

echo "== 3. Memory: what keeps being killed, and why?"
systemctl show brewbase-orders -p Result -p NRestarts -p MemoryCurrent -p MemoryMax
journalctl -k --since "@$(cat /var/lib/c02-lab17/started)" --no-pager | grep -E 'Killed process' | tail -n 3 || true
grep -n CACHE_MODE "$envf"
echo "fix: bounded cache again; keep MemoryMax and add MemoryHigh as an early brake"
sed -i 's/^ORDERS_CACHE_MODE=.*/ORDERS_CACHE_MODE=bounded/' "$envf"
mkdir -p /etc/systemd/system/brewbase-orders.service.d
printf '[Service]\nMemoryHigh=192M\nMemoryMax=256M\n' > /etc/systemd/system/brewbase-orders.service.d/30-memory.conf
systemctl daemon-reload
systemctl reset-failed brewbase-orders
systemctl restart brewbase-orders

echo "== 4. Prevention: log rotation and cache ageing"
cat > /etc/logrotate.d/brewbase <<'EOF'
/var/log/brewbase/*.log {
    daily
    rotate 7
    maxsize 50M
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
}
EOF
logrotate -d /etc/logrotate.d/brewbase 2>&1 | tail -n 3
echo 'd /var/cache/brewbase/menu-render 0750 brewbase brewbase 1d' > /etc/tmpfiles.d/brewbase-cache.conf
systemd-tmpfiles --create /etc/tmpfiles.d/brewbase-cache.conf

echo "== 5. Verify, then watch for ${stable} s"
for _ in $(seq 50); do curl -fs --max-time 2 http://127.0.0.1:3000/healthz >/dev/null && break; sleep 0.2; done
curl -s -w '  POST /orders -> %{http_code}\n' -H 'Content-Type: application/json' -d '{"item":"flat white"}' \
     http://127.0.0.1:3000/orders
for ((t = 0; t < stable + 5; t += 15)); do
  echo "$(date +%T) $(systemctl is-active brewbase-orders) mem=$(( $(systemctl show brewbase-orders -P MemoryCurrent) / 1048576 ))MiB"
  sleep 15
done
