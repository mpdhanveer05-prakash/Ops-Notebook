#!/usr/bin/env bash
# C16-LAB09 check: PASS/FAIL lines; non-zero exit on any failure.
set -uo pipefail
S=""; [ "$(id -u)" -eq 0 ] || S="sudo"
rc=0
t()  { local d=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS $d"; else echo "FAIL $d"; rc=1; fi; }
nt() { local d=$1; shift; if "$@" >/dev/null 2>&1; then echo "FAIL $d"; rc=1; else echo "PASS $d"; fi; }
inns() { local ns=$1; shift; $S ip netns exec "$ns" "$@"; }
web_app()      { inns c16-web curl -fsS --max-time 3 http://10.10.2.10:3000/healthz | grep -q '"ok"'; }
web_app_3001() { inns c16-web curl -fsS --max-time 3 http://10.10.2.10:3001/x; }
host_app()     { curl -fsS --max-time 2 http://10.10.2.10:3000/healthz; }
host_web()     { curl -fsS --max-time 3 http://10.10.1.10:8080/ | grep -q Brewbase; }
app_net()      { inns c16-app curl -fsS --max-time 3 http://198.51.100.1:8000/hello.txt | grep -q hello; }
app_stateful() { inns c16-app nft list ruleset | grep -q 'ct state established,related accept'; }
rtr_stateless() { ! inns c16-rtr nft list table inet c16acl | grep -q 'ct state'; }
rtr_has_eph()  { inns c16-rtr nft list table inet c16acl | grep -q '32768-60999'; }
t  "web can reach orders-api on port 3000 (stateful app rule, stateless router rules in both directions)" web_app
nt "web cannot reach app on port 3001 (only 3000 is allowed)" web_app_3001
nt "host cannot reach app" host_app
t  "host still reaches web on 8080" host_web
t  "app still reaches the internet service through NAT" app_net
t  "app namespace uses connection tracking (ct state established,related)" app_stateful
t  "router rule set is stateless (no ct state match)" rtr_stateless
t  "router rule set includes the ephemeral port range 32768-60999" rtr_has_eph
exit $rc
