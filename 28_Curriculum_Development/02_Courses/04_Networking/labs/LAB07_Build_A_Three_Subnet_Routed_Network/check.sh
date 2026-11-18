#!/usr/bin/env bash
# C04-LAB07 check.sh
# Validates the learner's topology: forwarding enabled, all routes present, full reachability.
set -euo pipefail

PASS=0
FAIL=0

check() {
  local desc="$1"; shift
  if "$@" &>/dev/null; then
    echo "PASS  $desc"
    ((PASS++))
  else
    echo "FAIL  $desc"
    ((FAIL++))
  fi
}

echo "=== C04-LAB07 check ==="

# 1. Namespaces exist
for ns in h1 r1 r2 h3; do
  check "namespace $ns exists" ip netns exec "$ns" true
done

# 2. IP forwarding enabled on routers
check "r1 IP forwarding enabled" bash -c 'test "$(ip netns exec r1 sysctl -n net.ipv4.ip_forward)" = "1"'
check "r2 IP forwarding enabled" bash -c 'test "$(ip netns exec r2 sysctl -n net.ipv4.ip_forward)" = "1"'

# 3. Addresses reachable on adjacent links
check "h1 can reach r1 (10.7.1.1)"    ip netns exec h1 ping -c 1 -W 2 10.7.1.1
check "h3 can reach r2 (10.7.3.1)"    ip netns exec h3 ping -c 1 -W 2 10.7.3.1
check "r1 can reach r2 transit (10.7.12.2)" ip netns exec r1 ping -c 1 -W 2 10.7.12.2

# 4. End-to-end reachability
check "h1 can reach h3 (10.7.3.10)"   ip netns exec h1 ping -c 2 -W 3 10.7.3.10
check "h3 can reach h1 (10.7.1.10)"   ip netns exec h3 ping -c 2 -W 3 10.7.1.10

# 5. TTL check: h1->h3 should arrive with TTL 62 (64-2 hops)
TTL=$(ip netns exec h1 ping -c 1 -W 2 10.7.3.10 2>/dev/null | grep -oP 'ttl=\K[0-9]+' | head -1)
if [ "$TTL" = "62" ]; then
  echo "PASS  TTL from h1 to h3 is 62 (2 router hops)"
  ((PASS++))
else
  echo "FAIL  TTL from h1 to h3 is $TTL (expected 62)"
  ((FAIL++))
fi

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
