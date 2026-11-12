#!/usr/bin/env bash
# C02-LAB18 check.
#   On ubu1 or rocky1 (the real lab):  bash check.sh   static host-only address, names, health check by name
#   After setup.sh (simulation/CI):    bash check.sh   the same checks inside the lab18-* namespaces
#   bash check.sh --cleaned            confirm cleanup.sh removed the simulation
# Variables for the real lab: LAB18_NET (default 192.168.56.), LAB18_IFACE (default: the interface holding LAB18_NET).
# Re-runs itself with sudo. Exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env LAB18_NET="${LAB18_NET:-}" LAB18_IFACE="${LAB18_IFACE:-}" bash "$0" "$@"

state=/var/lib/c02-lab18
net=${LAB18_NET:-192.168.56.}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  ip netns list | grep -q lab18- && fail "lab18 namespaces still exist" || pass "no lab18 namespaces"
  [[ -e /etc/netns/lab18-ubu1 || -e /etc/netns/lab18-rocky1 ]] && fail "/etc/netns/lab18-* still exists" || pass "/etc/netns is clean"
  systemctl is-active --quiet lab18-orders && fail "lab18-orders still runs" || pass "lab18-orders stopped"
  [[ -e $state ]] && fail "$state still exists" || pass "lab state removed"
  exit $((fails > 0))
fi

if [[ -f $state/sim ]]; then
  echo "(simulation mode: checking the lab18-ubu1 and lab18-rocky1 namespaces)"
  nsx() { local ns=$1; shift; ip netns exec "$ns" "$@"; }
  for pair in lab18-ubu1:192.168.56.11 lab18-rocky1:192.168.56.12; do
    ns=${pair%%:*}; ip4=${pair#*:}
    ip -n "$ns" -4 -o addr show dev enp0s8 | grep -q " $ip4/24 " && pass "$ns enp0s8 has $ip4/24" || fail "$ns enp0s8 lacks $ip4/24"
  done
  [[ $(nsx lab18-rocky1 getent hosts ubu1 | awk '{print $1}') == 192.168.56.11 ]] && pass "rocky1 resolves ubu1 to 192.168.56.11" \
    || fail "rocky1 cannot resolve ubu1 (hosts file)"
  [[ $(nsx lab18-ubu1 getent hosts rocky1 | awk '{print $1}') == 192.168.56.12 ]] && pass "ubu1 resolves rocky1 to 192.168.56.12" \
    || fail "ubu1 cannot resolve rocky1 (hosts file)"
  nsx lab18-rocky1 ping -c 1 -W 1 ubu1 >/dev/null 2>&1 && pass "rocky1 can ping ubu1 by name" || fail "rocky1 cannot ping ubu1"
  nsx lab18-ubu1 ss -ltnH 'sport = :3000' | grep -q '192.168.56.11:3000' && pass "ubu1 listens on 192.168.56.11:3000" \
    || fail "ubu1 does not listen on 192.168.56.11:3000 ($(nsx lab18-ubu1 ss -ltnH 'sport = :3000' | awk '{print $4}'))"
  code=$(nsx lab18-rocky1 curl -s -o /dev/null -w '%{http_code}' --max-time 3 http://ubu1:3000/healthz || true)
  [[ $code == 200 ]] && pass "rocky1: curl http://ubu1:3000/healthz -> 200" || fail "rocky1: curl http://ubu1:3000/healthz -> ${code:-no answer}"
  y=$state/netplan/etc/netplan/60-hostonly.yaml
  if [[ -f $y ]]; then
    [[ $(stat -c %a "$y") == 600 ]] && pass "netplan file has mode 600" || fail "netplan file mode is $(stat -c %a "$y"), use 600"
    grep -q '192.168.56.11/24' "$y" && grep -Eq 'dhcp4:[[:space:]]*(false|no)' "$y" && pass "netplan file sets 192.168.56.11/24 without DHCP" \
      || fail "netplan file lacks the static address or dhcp4: false"
    if command -v netplan >/dev/null; then
      netplan generate --root-dir "$state/netplan" >/dev/null 2>&1 && pass "netplan generate accepts the file" || fail "netplan generate rejects the file"
    fi
  else
    fail "no netplan file at $y"
  fi
else
  echo "(VM mode: checking this machine, $(hostname))"
  line=$(ip -4 -o addr show | awk -v n="$net" 'index($4, n) == 1' | head -n1)
  iface=${LAB18_IFACE:-$(awk '{print $2}' <<< "$line")}
  if [[ -n $line ]]; then
    pass "$iface has host-only address $(awk '{print $4}' <<< "$line")"
    [[ $line != *dynamic* ]] && pass "the address is static (not from DHCP)" || fail "the address is still from DHCP ('dynamic')"
  else
    fail "no address in ${net}0/24 on any interface"
  fi
  for h in ubu1 rocky1; do
    a=$(getent hosts "$h" | awk '{print $1}' | head -n1)
    [[ $a == "$net"* ]] && pass "$h resolves to $a" || fail "$h resolves to '${a:-nothing}', expected ${net}x"
  done
  if [[ $(hostname -s) == ubu1 ]]; then
    ss -ltnH 'sport = :3000' | grep -q "${net}[0-9]*:3000" && pass "brewbase-orders listens on the host-only address" \
      || fail "nothing listens on ${net}x:3000 (ORDERS_BIND?)"
  fi
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 http://ubu1:3000/healthz || true)
  [[ $code == 200 ]] && pass "curl http://ubu1:3000/healthz -> 200" || fail "curl http://ubu1:3000/healthz -> ${code:-no answer}"
fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
