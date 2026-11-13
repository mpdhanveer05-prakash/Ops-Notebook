#!/usr/bin/env bash
# netlab.sh: the miniature VPC used by C16-LAB08, LAB09 and LAB11 (needs root, Linux, iproute2, nftables).
#
#   Topology (names are namespaces; the host plays "the internet"):
#
#     host 198.51.100.1/30 --[h-up|r-up]-- c16-rtr (198.51.100.2/30)
#                                            |-- r-web 10.10.1.1/24 --[w-eth]-- c16-web 10.10.1.10  (public subnet)
#                                            |-- r-app 10.10.2.1/24 --[a-eth]-- c16-app 10.10.2.10  (private subnet)
#                                            `-- r-db  10.10.3.1/24 --[d-eth]-- c16-db  10.10.3.10  (data subnet, only if WITH_DB=1)
#
# Usage: sudo bash netlab.sh up|down|status          (environment: WITH_DB=1 adds the data subnet)
# Library use: source it (it does nothing until a function is called).
set -euo pipefail

NS_WEB=c16-web; NS_APP=c16-app; NS_RTR=c16-rtr; NS_DB=c16-db
NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
NL_FILES="${NL_FILES:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"

nl_need_root() { [ "$(id -u)" -eq 0 ] || { echo "netlab: run as root (sudo)" >&2; exit 1; }; }
nl_has_ns() { [ -e "/var/run/netns/$1" ] || [ -e "/run/netns/$1" ]; }
nl_ns() { local ns=$1; shift; ip netns exec "$ns" "$@"; }

nl_pair() { # nl_pair HOSTSIDE NSSIDE-IF NSA NSB ADDR_A ADDR_B : create a veth pair between two namespaces ("" = host)
  local ifa=$1 ifb=$2 nsa=$3 nsb=$4 aa=$5 ab=$6
  ip link add "$ifa" type veth peer name "$ifb"
  [ -n "$nsa" ] && ip link set "$ifa" netns "$nsa"
  [ -n "$nsb" ] && ip link set "$ifb" netns "$nsb"
  if [ -n "$nsa" ]; then nl_ns "$nsa" ip addr add "$aa" dev "$ifa"; nl_ns "$nsa" ip link set "$ifa" up
  else ip addr add "$aa" dev "$ifa"; ip link set "$ifa" up; fi
  if [ -n "$nsb" ]; then nl_ns "$nsb" ip addr add "$ab" dev "$ifb"; nl_ns "$nsb" ip link set "$ifb" up
  else ip addr add "$ab" dev "$ifb"; ip link set "$ifb" up; fi
}

nl_up() {
  nl_need_root
  nl_down quiet
  local n; for n in $NS_WEB $NS_APP $NS_RTR ${WITH_DB:+$NS_DB}; do ip netns add "$n"; nl_ns "$n" ip link set lo up; done
  nl_pair h-up r-up "" $NS_RTR 198.51.100.1/30 198.51.100.2/30
  nl_pair r-web w-eth $NS_RTR $NS_WEB 10.10.1.1/24 10.10.1.10/24
  nl_pair r-app a-eth $NS_RTR $NS_APP 10.10.2.1/24 10.10.2.10/24
  nl_ns $NS_WEB ip route add default via 10.10.1.1
  nl_ns $NS_APP ip route add default via 10.10.2.1
  if [ -n "${WITH_DB:-}" ]; then
    nl_pair r-db d-eth $NS_RTR $NS_DB 10.10.3.1/24 10.10.3.10/24
    nl_ns $NS_DB ip route add default via 10.10.3.1
  fi
  nl_ns $NS_RTR sysctl -qw net.ipv4.ip_forward=1
  ip route replace 10.10.1.0/24 via 198.51.100.2     # the "internet" can reach the public subnet only
  nl_nat_and_basic_fw
  mkdir -p "$NL_RUN/web" "$NL_RUN/app" "$NL_RUN/inet"
  echo '<!doctype html><html><head><title>Brewbase</title></head><body><h1>Brewbase</h1></body></html>' > "$NL_RUN/web/index.html"
  echo '{"status":"ok","service":"orders-api"}' > "$NL_RUN/app/healthz"
  echo 'hello from the internet' > "$NL_RUN/inet/hello.txt"
  nl_bg inet "" python3 -m http.server 8000 --bind 198.51.100.1 --directory "$NL_RUN/inet"
  nl_bg web $NS_WEB python3 -m http.server 8080 --bind 10.10.1.10 --directory "$NL_RUN/web"
  nl_bg app $NS_APP python3 -m http.server 3000 --bind 10.10.2.10 --directory "$NL_RUN/app"
  sleep 1
}

nl_nat_and_basic_fw() { # NAT for the private subnet, and one rule: the uplink may not start connections into the private subnets
  nl_ns $NS_RTR nft -f - <<'N'
table ip c16nat {
  chain post {
    type nat hook postrouting priority 100; policy accept;
    oifname "r-up" ip saddr 10.10.2.0/24 masquerade
    oifname "r-up" ip saddr 10.10.3.0/24 masquerade
  }
}
table inet c16fw {
  chain forward {
    type filter hook forward priority 0; policy accept;
    iifname "r-up" oifname { "r-app", "r-db" } ct state new drop
  }
}
N
}

nl_bg() { # nl_bg NAME NAMESPACE|"" command... : start a background process, remember its PID
  local name=$1 ns=$2; shift 2
  mkdir -p "$NL_RUN"
  if [ -n "$ns" ]; then nohup ip netns exec "$ns" "$@" > "$NL_RUN/$name.log" 2>&1 & else nohup "$@" > "$NL_RUN/$name.log" 2>&1 & fi
  echo $! > "$NL_RUN/$name.pid"
}
nl_kill() { local f="$NL_RUN/$1.pid"; [ -f "$f" ] && { kill "$(cat "$f")" 2>/dev/null || true; rm -f "$f"; }; return 0; }

nl_down() {
  local n
  for n in inet web app db; do nl_kill "$n"; done
  # processes started through "ip netns exec" can outlive the wrapper; stop anything still inside the namespaces
  for n in $NS_WEB $NS_APP $NS_RTR $NS_DB; do
    if nl_has_ns "$n"; then
      ip netns pids "$n" 2>/dev/null | xargs -r kill 2>/dev/null || true
      ip netns del "$n" 2>/dev/null || true
    fi
  done
  ip link del h-up 2>/dev/null || true
  ip route del 10.10.1.0/24 2>/dev/null || true
  [ "${1:-}" = quiet ] || echo "netlab: torn down"
}

nl_status() {
  ip netns list | grep c16 || echo "no c16 namespaces"
  for n in $NS_WEB $NS_APP $NS_RTR $NS_DB; do
    nl_has_ns "$n" && { echo "--- $n"; nl_ns "$n" ip -brief addr; nl_ns "$n" ip route; }
  done
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  case "${1:-}" in
    up) nl_up; echo "netlab: up. Try: curl http://10.10.1.10:8080/" ;;
    down) nl_need_root; nl_down ;;
    status) nl_status ;;
    *) echo "usage: sudo bash netlab.sh up|down|status" >&2; exit 2 ;;
  esac
fi
