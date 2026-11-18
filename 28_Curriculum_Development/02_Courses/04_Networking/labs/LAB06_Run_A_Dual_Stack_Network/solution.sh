#!/usr/bin/env bash
# C04-LAB06 reference solution: capture, start radvd in r1, start a dual-stack web server in h2.
set -euo pipefail
LAB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=files/lab_env.sh
source "$LAB_DIR/files/lab_env.sh"

# Idempotent: stop anything a previous run started inside the lab's namespaces.
lab_kill_ns "${NODES[@]}"
sleep 1
mkdir -p "$LAB_RUN/www"
rm -f "$LAB_RUN"/*.pid /tmp/lab06-nd.pcap

# 1. Capture ICMPv6 on h1 (in the background) so the RA and NS/NA exchange is recorded.
#    -U writes each packet to the file immediately; /tmp is used because tcpdump drops root privileges.
ip netns exec h1 tcpdump -U -ni eth0 -w /tmp/lab06-nd.pcap icmp6 </dev/null >"$LAB_RUN/tcpdump.log" 2>&1 &
sleep 2

# 2. Start radvd inside r1 with the lab configuration (radvd refuses world-writable config files).
install -m 0644 "$LAB_FILES/radvd.conf" "$LAB_RUN/radvd.conf"
ip netns exec r1 radvd -C "$LAB_RUN/radvd.conf" -p "$LAB_RUN/radvd.pid"

# 3. Start a web server in h2 on the IPv6 wildcard address :: (one dual-stack socket).
echo "Brewbase shop server h2" >"$LAB_RUN/www/index.html"
ip netns exec h2 python3 -m http.server 8080 --bind :: --directory "$LAB_RUN/www" \
  </dev/null >"$LAB_RUN/http.log" 2>&1 &

# 4. Give SLAAC and Duplicate Address Detection a few seconds.
sleep 5
ip -n h1 -6 addr show dev eth0
ip -n h1 -6 route show
