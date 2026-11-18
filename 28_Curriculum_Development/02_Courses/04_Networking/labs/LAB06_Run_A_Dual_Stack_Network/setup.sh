#!/usr/bin/env bash
# C04-LAB06 setup: build the IPv4-only starting network (r1, h1, h2) with netlab.
set -euo pipefail
LAB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=files/lab_env.sh
source "$LAB_DIR/files/lab_env.sh"

lab_need ip:iproute2 radvd:radvd tcpdump:tcpdump curl:curl python3:python3

# Start from a clean state if the lab was run before.
lab_kill_ns "${NODES[@]}"
"${NETLAB[@]}" down "$TOPOLOGY" >/dev/null
rm -rf "$LAB_RUN" /tmp/lab06-nd.pcap
mkdir -p "$LAB_RUN"

"${NETLAB[@]}" up "$TOPOLOGY"
echo "setup: IPv4 is configured; hosts have only link-local IPv6 until radvd runs in r1."
