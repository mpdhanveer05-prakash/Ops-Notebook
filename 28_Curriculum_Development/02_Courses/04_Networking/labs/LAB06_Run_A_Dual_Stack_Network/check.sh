#!/usr/bin/env bash
# C04-LAB06 check: prints PASS/FAIL lines and exits non-zero if anything fails.
set -euo pipefail
LAB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=files/lab_env.sh
source "$LAB_DIR/files/lab_env.sh"

H1_V6=fd00:6:0:1:0:ff:fe06:110
H2_V6=fd00:6:0:2:0:ff:fe06:210

for n in "${NODES[@]}"; do
  if ! ip netns list | awk '{print $1}' | grep -qx "$n"; then
    fail "namespace $n does not exist (run setup.sh)"
    echo "RESULT: $FAILS check(s) failed"
    exit 1
  fi
done

if ns_runs r1 radvd; then pass "radvd is running inside r1"; else fail "radvd is not running inside r1"; fi

# SLAAC addresses: wait up to 25 s for the RA to arrive and for DAD to finish (address present, not tentative).
slaac_ok() { ip -n "$1" -6 addr show dev eth0 | grep "inet6 $2/64" | grep -qv tentative; }
for _ in $(seq 1 25); do
  slaac_ok h1 "$H1_V6" && slaac_ok h2 "$H2_V6" && break
  sleep 1
done
if slaac_ok h1 "$H1_V6"; then pass "h1 built SLAAC address $H1_V6"; else fail "h1 has no usable SLAAC address $H1_V6"; fi
if slaac_ok h2 "$H2_V6"; then pass "h2 built SLAAC address $H2_V6"; else fail "h2 has no usable SLAAC address $H2_V6"; fi

for h in h1 h2; do
  if ip -n "$h" -6 route show default | grep -q 'proto ra'; then
    pass "$h has an IPv6 default route learned from a router advertisement"
  else
    fail "$h has no RA-learned IPv6 default route"
  fi
done

ping_ok() { ip netns exec "$1" ping -c 2 -W 2 "$2" >/dev/null 2>&1; }
if ping_ok h1 10.6.2.10; then pass "IPv4 ping h1 -> h2"; else fail "IPv4 ping h1 -> h2"; fi
if ping_ok h2 10.6.1.10; then pass "IPv4 ping h2 -> h1"; else fail "IPv4 ping h2 -> h1"; fi
if ping_ok h1 "$H2_V6"; then pass "IPv6 ping h1 -> h2"; else fail "IPv6 ping h1 -> h2"; fi
if ping_ok h2 "$H1_V6"; then pass "IPv6 ping h2 -> h1"; else fail "IPv6 ping h2 -> h1"; fi

ra_lines=""
[[ -s /tmp/lab06-nd.pcap ]] && ra_lines=$(tcpdump -nr /tmp/lab06-nd.pcap 'icmp6 and ip6[40] == 134' 2>/dev/null || true)
if grep -q 'router advertisement' <<<"$ra_lines"; then
  pass "capture /tmp/lab06-nd.pcap contains a router advertisement"
else
  fail "no router advertisement found in /tmp/lab06-nd.pcap (capture on h1 eth0 while radvd starts)"
fi

if ip netns exec h2 ss -Hltn 'sport = :8080' | grep -q LISTEN; then
  pass "h2 has a listening socket on TCP port 8080"
else
  fail "nothing listens on TCP port 8080 in h2"
fi

code4=$(ip netns exec h1 curl -4 -s -m 5 -o /dev/null -w '%{http_code}' http://10.6.2.10:8080/ || true)
code6=$(ip netns exec h1 curl -6 -s -m 5 -o /dev/null -w '%{http_code}' "http://[$H2_V6]:8080/" || true)
if [[ $code4 == 200 ]]; then pass "web server answers over IPv4 (HTTP 200)"; else fail "web server over IPv4 returned '$code4'"; fi
if [[ $code6 == 200 ]]; then pass "web server answers over IPv6 (HTTP 200)"; else fail "web server over IPv6 returned '$code6'"; fi

if [[ $FAILS -eq 0 ]]; then
  echo "RESULT: all checks passed"
else
  echo "RESULT: $FAILS check(s) failed"
  exit 1
fi
