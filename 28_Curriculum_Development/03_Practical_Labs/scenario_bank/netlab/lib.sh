#!/usr/bin/env bash
# netlab helper library: build small networks out of Linux network namespaces on one machine.
# Sourced by the `netlab` CLI and by topology files. Requires root (sudo) and iproute2.
#
# Vocabulary used in the C04 Networking labs:
#   node   = a network namespace that acts as a host, router or switch (h1, r1, sw1 ...)
#   link   = a veth pair: a virtual cable with one end in each node
#   bridge = a Linux bridge inside a node: a virtual switch
#
# STATUS: draft, written 2026-11-12, not yet executed. Must pass CI (ubuntu-24.04) before any lab using it is validated.

set -euo pipefail

NETLAB_STATE_DIR="${NETLAB_STATE_DIR:-/run/netlab}"
NETLAB_TOPOLOGY="${NETLAB_TOPOLOGY:-adhoc}"

nl_die() { echo "netlab: $*" >&2; exit 1; }

nl_require_root() {
  [[ ${EUID:-$(id -u)} -eq 0 ]] || nl_die "run as root, e.g. sudo netlab $*"
  command -v ip >/dev/null || nl_die "the ip command (package iproute2) is missing"
}

nl_state_file() { echo "${NETLAB_STATE_DIR}/${NETLAB_TOPOLOGY}.nodes"; }

# nl_node NAME : create a namespace (a "machine") with its loopback up, and remember it for cleanup.
nl_node() {
  local name=$1
  [[ $name =~ ^[a-z][a-z0-9-]{0,14}$ ]] || nl_die "node name '$name' must be lowercase letters/digits/-, max 15 chars"
  if ip netns list | awk '{print $1}' | grep -qx "$name"; then
    nl_die "a namespace called '$name' already exists (run: sudo netlab down $NETLAB_TOPOLOGY, or sudo netlab reset)"
  fi
  ip netns add "$name"
  ip -n "$name" link set lo up
  mkdir -p "$NETLAB_STATE_DIR"
  echo "$name" >>"$(nl_state_file)"
}

# nl_link NODE_A IF_A NODE_B IF_B : connect two nodes with a virtual cable (veth pair).
nl_link() {
  local a=$1 ifa=$2 b=$3 ifb=$4
  ip link add "$ifa" netns "$a" type veth peer name "$ifb" netns "$b"
  ip -n "$a" link set "$ifa" up
  ip -n "$b" link set "$ifb" up
}

# nl_bridge NODE BRIDGE : create a virtual switch inside a node.
nl_bridge() {
  local node=$1 br=$2
  ip -n "$node" link add "$br" type bridge
  ip -n "$node" link set "$br" up
}

# nl_attach NODE IF BRIDGE : plug an interface into a bridge (a switch port).
nl_attach() {
  local node=$1 ifname=$2 br=$3
  ip -n "$node" link set "$ifname" master "$br"
  ip -n "$node" link set "$ifname" up
}

# nl_addr NODE IF CIDR : give an interface an address, e.g. nl_addr h1 eth0 10.0.12.1/24
nl_addr() {
  local node=$1 ifname=$2 cidr=$3
  ip -n "$node" addr add "$cidr" dev "$ifname"
  ip -n "$node" link set "$ifname" up
}

# nl_route NODE DESTINATION GATEWAY : add a route, e.g. nl_route h1 default 10.0.1.1
nl_route() {
  local node=$1 dest=$2 via=$3
  ip -n "$node" route add "$dest" via "$via"
}

# nl_forwarding NODE : turn a node into a router (forward IPv4 and IPv6 packets between its interfaces).
nl_forwarding() {
  local node=$1
  ip netns exec "$node" sysctl -qw net.ipv4.ip_forward=1
  ip netns exec "$node" sysctl -qw net.ipv6.conf.all.forwarding=1
}

# nl_down_topology NAME : delete every namespace that topology NAME created (deleting a namespace removes its interfaces).
nl_down_topology() {
  local NETLAB_TOPOLOGY=$1 f n
  f=$(nl_state_file)
  [[ -f $f ]] || { echo "netlab: topology '$1' is not running"; return 0; }
  while read -r n; do
    [[ -n $n ]] && ip netns delete "$n" 2>/dev/null || true
  done <"$f"
  rm -f "$f"
}
