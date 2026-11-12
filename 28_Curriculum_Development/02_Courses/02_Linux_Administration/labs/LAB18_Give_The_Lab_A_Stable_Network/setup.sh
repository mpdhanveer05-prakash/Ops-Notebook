#!/usr/bin/env bash
# C02-LAB18 setup for the SIMULATION (rehearsal mode, and what CI runs): two network namespaces, lab18-ubu1 and
# lab18-rocky1, joined by a virtual cable (a veth pair) whose ends are both named enp0s8, like the host-only NICs.
# Neither end has an address yet, and a brewbase-orders stub runs inside lab18-ubu1 listening on 127.0.0.1:3000.
# Nothing touches the machine's real interfaces, routes, /etc/hosts or SSH. Ubuntu 24.04 or Rocky 9; needs root.
# The real lab on ubu1 and rocky1 needs no setup: follow README.md and run check.sh on each VM.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab18
for tool in ip ss curl python3 systemd-run; do
  command -v "$tool" >/dev/null || { echo "setup: $tool is missing" >&2; exit 1; }
done
bash "$here/cleanup.sh" >/dev/null 2>&1 || true
mkdir -p "$state/netplan/etc/netplan"
touch "$state/sim"

ip netns add lab18-ubu1
ip netns add lab18-rocky1
ip link add lab18-a type veth peer name lab18-b
ip link set lab18-a netns lab18-ubu1
ip link set lab18-b netns lab18-rocky1
ip -n lab18-ubu1 link set lab18-a name enp0s8
ip -n lab18-rocky1 link set lab18-b name enp0s8
for ns in lab18-ubu1 lab18-rocky1; do
  ip -n "$ns" link set lo up
  ip -n "$ns" link set enp0s8 up
  mkdir -p "/etc/netns/$ns"                        # ip netns exec bind-mounts this hosts file over /etc/hosts
  printf '127.0.0.1 localhost\n' > "/etc/netns/$ns/hosts"
done

install -D -m 0644 "$here/files/orders_api.py" "$state/orders_api.py"
systemd-run --quiet --unit=lab18-orders --uid=nobody -p NetworkNamespacePath=/run/netns/lab18-ubu1 \
  -E ORDERS_BIND=127.0.0.1 -E ORDERS_PORT=3000 -E ORDERS_LOG_DIR=/tmp \
  /usr/bin/python3 "$state/orders_api.py"
sleep 1

echo "== Simulation ready: two 'servers' with no host-only addresses yet"
for ns in lab18-ubu1 lab18-rocky1; do echo "-- $ns"; ip -n "$ns" -brief address; done
echo "-- listeners in lab18-ubu1:"; ip netns exec lab18-ubu1 ss -ltn
echo "Work in the namespaces with: sudo ip netns exec lab18-ubu1 bash   (and lab18-rocky1). See README.md."
