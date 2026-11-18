#!/usr/bin/env bash
# C04-LAB07 cleanup.sh
# Removes all namespaces created by setup.sh. veth pairs are deleted automatically
# when the namespace they belong to is removed.
set -euo pipefail

echo "[cleanup] Removing network namespaces..."
for ns in h1 r1 r2 h3; do
  if ip netns list | grep -q "^$ns"; then
    ip netns del "$ns"
    echo "[cleanup]   deleted $ns"
  else
    echo "[cleanup]   $ns not found (already removed?)"
  fi
done
echo "[cleanup] Done."
