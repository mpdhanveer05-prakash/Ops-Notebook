#!/usr/bin/env bash
# C02-LAB18 reference solution for the SIMULATION: address both ends, add names to each "server's" hosts file,
# move brewbase-orders from 127.0.0.1 to the host-only address, prove reachability by name, and write and
# validate ubu1's netplan file (in a scratch root, never applied to this machine). Needs root. Run setup.sh first.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab18
[[ -f $state/sim ]] || { echo "solution.sh: run setup.sh first (simulation only)"; exit 1; }
nsx() { local ns=$1; shift; ip netns exec "$ns" "$@"; }

echo "== 1. Static addresses on enp0s8 (the runtime equivalent of netplan/nmcli)"
ip -n lab18-ubu1 -4 addr show dev enp0s8 | grep -q 192.168.56.11 || ip -n lab18-ubu1 addr add 192.168.56.11/24 dev enp0s8
ip -n lab18-rocky1 -4 addr show dev enp0s8 | grep -q 192.168.56.12 || ip -n lab18-rocky1 addr add 192.168.56.12/24 dev enp0s8
for ns in lab18-ubu1 lab18-rocky1; do ip -n "$ns" -brief address show dev enp0s8; ip -n "$ns" route; done

echo "== 2. Names in /etc/hosts (each namespace has its own copy under /etc/netns/)"
for ns in lab18-ubu1 lab18-rocky1; do
  grep -q ' ubu1$' "/etc/netns/$ns/hosts" || printf '192.168.56.11 ubu1\n192.168.56.12 rocky1\n' >> "/etc/netns/$ns/hosts"
done
nsx lab18-rocky1 getent hosts ubu1
nsx lab18-rocky1 ping -c 2 -W 1 ubu1

echo "== 3. Expose brewbase-orders on the host-only address"
systemctl stop lab18-orders 2>/dev/null || true
systemctl reset-failed lab18-orders 2>/dev/null || true
systemd-run --quiet --unit=lab18-orders --uid=nobody -p NetworkNamespacePath=/run/netns/lab18-ubu1 \
  -E ORDERS_BIND=192.168.56.11 -E ORDERS_PORT=3000 -E ORDERS_LOG_DIR=/tmp \
  /usr/bin/python3 "$state/orders_api.py"
for _ in $(seq 25); do nsx lab18-rocky1 curl -fs --max-time 1 http://ubu1:3000/healthz >/dev/null && break; sleep 0.2; done
nsx lab18-ubu1 ss -ltn 'sport = :3000'
nsx lab18-rocky1 curl -s -o /dev/null -w 'rocky1: GET http://ubu1:3000/healthz -> %{http_code}\n' http://ubu1:3000/healthz

echo "== 4. ubu1's netplan file, validated in a scratch root (not applied here)"
install -m 0600 "$here/files/60-hostonly.yaml" "$state/netplan/etc/netplan/60-hostonly.yaml"
if command -v netplan >/dev/null; then
  netplan generate --root-dir "$state/netplan" && echo "netplan generate: OK" || echo "netplan generate reported a problem"
  ls "$state/netplan/run/systemd/network/" 2>/dev/null || true
else
  echo "netplan is not installed here (Rocky): validation skipped"
fi
