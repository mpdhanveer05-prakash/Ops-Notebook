#!/usr/bin/env bash
# C02-LAB17 check: space, inodes and memory recovered without a reboot, and prevention in place.
#   bash check.sh            check your work (the service must have run LAB17_STABLE seconds: 600, or 60 in CI)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# Needs root to inspect other users' open files: re-runs itself with sudo. Exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env CI="${CI:-false}" LAB17_STABLE="${LAB17_STABLE:-}" bash "$0" "$@"

state=/var/lib/c02-lab17
logs=/var/log/brewbase
cache=/var/cache/brewbase
envf=/etc/brewbase/orders.env
stable=${LAB17_STABLE:-600}; [[ -z ${LAB17_STABLE:-} && ${CI:-false} == true ]] && stable=60
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e /etc/systemd/system/brewbase-tracer.service ]] && fail "brewbase-tracer unit still exists" || pass "tracer unit is gone"
  mountpoint -q "$cache" 2>/dev/null && fail "$cache is still mounted" || pass "$cache is not mounted"
  mountpoint -q "$logs" 2>/dev/null && fail "$logs is still mounted" || pass "$logs is not a separate mount"
  [[ -e /etc/logrotate.d/brewbase ]] && fail "/etc/logrotate.d/brewbase still exists" || pass "logrotate policy removed"
  [[ -e $state ]] && fail "$state still exists" || pass "lab state removed"
  exit $((fails > 0))
fi
[[ -f $state/started ]] || { echo "FAIL run setup.sh first"; exit 1; }

# Disk space on the filesystem that holds the logs
read -r size avail < <(df -B1 --output=size,avail "$logs" | tail -n1)
pct=$(( avail * 100 / size ))
(( pct >= 20 )) && pass "filesystem of $logs has ${pct}% free" || fail "filesystem of $logs has only ${pct}% free (need 20%)"
held=0
for fd in /proc/[0-9]*/fd/*; do
  t=$(readlink "$fd" 2>/dev/null) || continue
  [[ $t == "$logs"/*' (deleted)' ]] && held=$((held + 1))
done
(( held == 0 )) && pass "no deleted files under $logs are held open" || fail "$held deleted file(s) under $logs are still held open (lsof +L1)"
[[ $(systemctl is-active brewbase-tracer 2>/dev/null || true) != active ]] && pass "the forgotten tracer is stopped" \
  || fail "brewbase-tracer is still running"

# Inodes on the cache volume
iuse=$(df --output=ipcent "$cache" | tail -n1 | tr -dc 0-9)
(( iuse <= 50 )) && pass "$cache inodes ${iuse}% used" || fail "$cache inodes ${iuse}% used"

# Memory and service health
grep -q '^ORDERS_CACHE_MODE=unbounded' "$envf" && fail "ORDERS_CACHE_MODE is still unbounded" || pass "cache mode is bounded"
max=$(systemctl show brewbase-orders -P MemoryMax); high=$(systemctl show brewbase-orders -P MemoryHigh)
[[ $max != infinity ]] && (( max <= 268435456 )) && pass "MemoryMax is set ($((max / 1048576)) MiB)" || fail "MemoryMax is '$max' (keep a limit of at most 256M)"
[[ $high != infinity ]] && pass "MemoryHigh is set ($((high / 1048576)) MiB)" || fail "MemoryHigh is not set"
if [[ $(systemctl is-active brewbase-orders) == active ]]; then
  since=$(systemctl show brewbase-orders -P ActiveEnterTimestampMonotonic)
  now=$(awk '{printf "%d", $1 * 1000000}' /proc/uptime)
  up=$(( (now - since) / 1000000 ))
  (( up >= stable )) && pass "brewbase-orders has been up ${up}s without a restart (>= ${stable}s)" \
    || fail "brewbase-orders has been up only ${up}s; it must stay up ${stable}s (wait and re-run)"
  mem=$(( $(systemctl show brewbase-orders -P MemoryCurrent) / 1048576 ))
  (( mem < 200 )) && pass "service memory is ${mem} MiB" || fail "service memory is ${mem} MiB and growing?"
else
  fail "brewbase-orders is not active"
fi
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 http://127.0.0.1:3000/healthz || true)
[[ $code == 200 ]] && pass "GET /healthz -> 200" || fail "GET /healthz -> ${code:-no answer}"
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 -H 'Content-Type: application/json' \
       -d '{"item": "check.sh test"}' http://127.0.0.1:3000/orders || true)
[[ $code == 201 ]] && pass "POST /orders -> 201 (log and cache writes work)" || fail "POST /orders -> ${code:-no answer}"

# Prevention
rot=$(grep -ls '/var/log/brewbase' /etc/logrotate.d/* 2>/dev/null | head -n1 || true)
if [[ -n $rot ]] && logrotate -d "$rot" >/dev/null 2>&1; then pass "logrotate policy $rot covers $logs and parses"
else fail "no working logrotate policy for $logs in /etc/logrotate.d"; fi

if ((fails == 0)); then echo "All checks passed. Finish the incident note."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
