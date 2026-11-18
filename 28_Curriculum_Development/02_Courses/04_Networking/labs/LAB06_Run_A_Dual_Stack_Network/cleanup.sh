#!/usr/bin/env bash
# C04-LAB06 cleanup: stop the lab's processes, remove the topology and temporary files.
set -euo pipefail
LAB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=files/lab_env.sh
source "$LAB_DIR/files/lab_env.sh"

lab_kill_ns "${NODES[@]}"
sleep 1
"${NETLAB[@]}" down "$TOPOLOGY"
rm -rf "$LAB_RUN" /tmp/lab06-nd.pcap
echo "cleanup: done"
