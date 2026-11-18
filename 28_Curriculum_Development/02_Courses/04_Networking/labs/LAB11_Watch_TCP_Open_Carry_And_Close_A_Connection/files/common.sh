#!/usr/bin/env bash
# Shared settings and helpers for the C04-LAB11 scripts (sourced, not run directly).
# Ubuntu Server 24.04 with netlab installed (C04-L02). The scripts run as a normal user and call sudo.

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="${C04_LAB11_DIR:-$HOME/c04-lab11}"
TOPO=tcp-pair
CLIENT_IP=10.11.0.10
SERVER_IP=10.11.0.20

need_netlab() {
  command -v netlab >/dev/null 2>&1 || {
    echo "ERROR: netlab is not installed. Install it as described in C04-L02 (scenario_bank/netlab/README.md)." >&2
    exit 1
  }
}

topo_running() { netlab status 2>/dev/null | grep -q "^${TOPO}:"; }

# kill_in_ns NODE...: stop every process still running inside these namespaces.
# (Deleting a namespace while processes run inside it would leave it alive but invisible.)
kill_in_ns() {
  local n pids
  for n in "$@"; do
    pids=$(sudo ip netns pids "$n" 2>/dev/null || true)
    if [[ -n $pids ]]; then
      # shellcheck disable=SC2086
      sudo kill $pids 2>/dev/null || true
    fi
  done
  sleep 0.3
}

# wait_listen NODE PORT: wait up to 5 s until a TCP listener exists on PORT inside NODE.
wait_listen() {
  local node=$1 port=$2 i
  for i in $(seq 50); do
    if sudo ip netns exec "$node" ss -Htln "sport = :$port" | grep -q .; then return 0; fi
    sleep 0.1
  done
  echo "ERROR: nothing listens on port $port in $node" >&2
  return 1
}

# cap_start NODE FILE FILTER...: start tcpdump on eth0 inside NODE, writing FILE; returns when it is capturing.
cap_start() {
  local node=$1 file=$2 log i
  shift 2
  log="$WORK/.tcpdump-$(basename "$file" .pcap).log"
  sudo rm -f "$file"
  sudo ip netns exec "$node" tcpdump -i eth0 -nn -U -Z root -s 128 -w "$file" "$@" >"$log" 2>&1 &
  for i in $(seq 50); do grep -q "listening on" "$log" 2>/dev/null && return 0; sleep 0.1; done
  echo "ERROR: tcpdump did not start; see $log" >&2
  return 1
}

# cap_stop FILE: stop the tcpdump that writes FILE (SIGINT makes it flush and close the file).
cap_stop() {
  local file=$1
  sleep 0.5
  sudo pkill -INT -f -- "-w $file" 2>/dev/null || true
  sleep 0.5
}
