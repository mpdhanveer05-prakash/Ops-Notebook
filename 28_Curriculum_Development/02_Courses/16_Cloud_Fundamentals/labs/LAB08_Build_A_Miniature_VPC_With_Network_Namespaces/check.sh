#!/usr/bin/env bash
# C16-LAB08 check: PASS/FAIL lines, non-zero exit on any failure. Run as a normal user with sudo, or as root.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab08}"
NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
S=""; [ "$(id -u)" -eq 0 ] || S="sudo"
rc=0
t() { # t DESCRIPTION command... : PASS if the command succeeds
  local d=$1; shift
  if "$@" >/dev/null 2>&1; then echo "PASS $d"; else echo "FAIL $d"; rc=1; fi
}
nt() { local d=$1; shift; if "$@" >/dev/null 2>&1; then echo "FAIL $d"; rc=1; else echo "PASS $d"; fi; }
inns() { local ns=$1; shift; $S ip netns exec "$ns" "$@"; }
hostweb() { curl -fsS --max-time 3 http://10.10.1.10:8080/ | grep -q Brewbase; }
webapp() { inns c16-web curl -fsS --max-time 3 http://10.10.2.10:3000/healthz | grep -q '"ok"'; }
appnet() { inns c16-app curl -fsS --max-time 3 http://198.51.100.1:8000/hello.txt | grep -q 'hello from the internet'; }
webnet() { inns c16-web curl -fsS --max-time 3 http://198.51.100.1:8000/hello.txt | grep -q 'hello from the internet'; }
hostapp() { curl -fsS --max-time 2 http://10.10.2.10:3000/healthz; }
hostapp_ping() { ping -c1 -W1 10.10.2.10; }
natseen() { grep -q '198.51.100.2' "$NL_RUN/inet.log"; }
nonatleak() { ! grep -q '^10.10.2.10 ' "$NL_RUN/inet.log"; }
masq() { $S ip netns exec c16-rtr nft list ruleset | grep -q masquerade; }
fwd() { [ "$($S ip netns exec c16-rtr sysctl -n net.ipv4.ip_forward)" = 1 ]; }
t "host reaches the web server in the public subnet (10.10.1.10:8080)" hostweb
t "web reaches orders-api in the private subnet (10.10.2.10:3000)" webapp
t "web (public subnet) reaches the internet service" webnet
t "app (private subnet) reaches the internet service through NAT" appnet
t "the internet service saw the router's address 198.51.100.2 as a client" natseen
t "the internet service never saw the private address 10.10.2.10" nonatleak
nt "host cannot reach app directly over HTTP" hostapp
nt "host cannot ping app" hostapp_ping
t "router namespace forwards packets (ip_forward=1)" fwd
t "router has a masquerade rule" masq
if [ -f "$LAB_DIR/cidr-plan.csv" ]; then
  if python3 "$LAB_DIR/cidrcheck.py" "$LAB_DIR/cidr-plan.csv" || python "$LAB_DIR/cidrcheck.py" "$LAB_DIR/cidr-plan.csv"; then :; else rc=1; fi
else
  echo "FAIL $LAB_DIR/cidr-plan.csv not found"; rc=1
fi
exit $rc
