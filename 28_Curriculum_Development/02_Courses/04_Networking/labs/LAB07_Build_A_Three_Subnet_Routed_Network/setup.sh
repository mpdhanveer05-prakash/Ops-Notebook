#!/usr/bin/env bash
# C04-LAB07 setup.sh
# Creates the four-namespace topology with interfaces and addresses but WITHOUT routes.
# The learner adds routes as the lab exercise.
set -euo pipefail

echo "[setup] Creating network namespaces..."
for ns in h1 r1 r2 h3; do
  ip netns add "$ns"
done

echo "[setup] Creating veth pairs and assigning to namespaces..."
ip link add h1-eth0 type veth peer name r1-eth1
ip link set h1-eth0 netns h1
ip link set r1-eth1 netns r1

ip link add r1-eth0 type veth peer name r2-eth0
ip link set r1-eth0 netns r1
ip link set r2-eth0 netns r2

ip link add r2-eth1 type veth peer name h3-eth0
ip link set r2-eth1 netns r2
ip link set h3-eth0 netns h3

echo "[setup] Assigning IP addresses..."
ip -n h1 addr add 10.7.1.10/24 dev h1-eth0
ip -n r1 addr add 10.7.1.1/24  dev r1-eth1
ip -n r1 addr add 10.7.12.1/30 dev r1-eth0
ip -n r2 addr add 10.7.12.2/30 dev r2-eth0
ip -n r2 addr add 10.7.3.1/24  dev r2-eth1
ip -n h3 addr add 10.7.3.10/24 dev h3-eth0

echo "[setup] Bringing interfaces up..."
for ns in h1 r1 r2 h3; do
  ip -n "$ns" link set lo up
done
ip -n h1 link set h1-eth0 up
ip -n r1 link set r1-eth1 up
ip -n r1 link set r1-eth0 up
ip -n r2 link set r2-eth0 up
ip -n r2 link set r2-eth1 up
ip -n h3 link set h3-eth0 up

echo "[setup] Done. Namespaces: h1 r1 r2 h3"
echo "[setup] No routes added. Add them as part of the lab."
echo "[setup] IP forwarding is NOT enabled on r1 or r2 yet."
