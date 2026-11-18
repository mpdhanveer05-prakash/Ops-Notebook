#!/usr/bin/env bash
# C04-LAB07 solution.sh
# Enables IP forwarding and adds all required static routes.
# Run after setup.sh.
set -euo pipefail

echo "[solution] Enabling IP forwarding on r1 and r2..."
ip netns exec r1 sysctl -w net.ipv4.ip_forward=1
ip netns exec r2 sysctl -w net.ipv4.ip_forward=1

echo "[solution] Adding static routes..."
ip -n h1 route add default via 10.7.1.1
ip -n r1 route add 10.7.3.0/24 via 10.7.12.2
ip -n r2 route add default via 10.7.12.1
ip -n h3 route add default via 10.7.3.1

echo "[solution] Routes added. Verifying with ip route get..."
echo "--- r1 route get 10.7.3.10 ---"
ip -n r1 route get 10.7.3.10
echo "--- r2 route get 10.7.1.10 ---"
ip -n r2 route get 10.7.1.10

echo "[solution] Testing end-to-end connectivity..."
ip netns exec h1 ping -c 1 -W 2 10.7.3.10 && echo "h1 -> h3: OK" || echo "h1 -> h3: FAIL"
ip netns exec h3 ping -c 1 -W 2 10.7.1.10 && echo "h3 -> h1: OK" || echo "h3 -> h1: FAIL"
echo "[solution] Done."
