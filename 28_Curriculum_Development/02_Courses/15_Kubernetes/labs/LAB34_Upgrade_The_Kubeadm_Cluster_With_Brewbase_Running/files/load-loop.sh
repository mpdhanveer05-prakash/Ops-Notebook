#!/usr/bin/env bash
# C15-LAB34: send a request to Brewbase every 200 ms through the first node that answers (NodePort 30080).
# A request counts as FAILED only if every node refuses it, like a load balancer with health checks.
# Usage: ./load-loop.sh NODE_IP [NODE_IP...]   (run on your host or any machine that can reach the nodes; Ctrl+C prints totals)
# Writes one line per failure to load.log in the current directory.
set -uo pipefail
[ "$#" -ge 1 ] || { echo "usage: $0 NODE_IP [NODE_IP...]" >&2; exit 2; }
NODES=("$@")
ok=0; failed=0
: > load.log
summary() { echo; echo "requests ok: $ok, failed: $failed"; echo "ok=$ok failed=$failed" > load.summary; [ "$failed" -eq 0 ]; }
trap 'summary; exit $?' INT TERM
while true; do
  done_ok=0
  for n in "${NODES[@]}"; do
    if curl -fs -o /dev/null -m 2 "http://$n:30080/"; then done_ok=1; break; fi
  done
  if [ "$done_ok" -eq 1 ]; then ok=$((ok + 1)); else failed=$((failed + 1)); echo "$(date -u +%FT%TZ) FAILED on all nodes" >> load.log; fi
  [ $(((ok + failed) % 50)) -eq 0 ] && printf '\rok=%d failed=%d' "$ok" "$failed"
  sleep 0.2
done
