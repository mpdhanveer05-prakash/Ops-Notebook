#!/usr/bin/env bash
# C16-LAB21 setup: zone A (api-a, db-a primary) and zone B (api-b, db-b replica with lag), a shared inventory stub,
# and one health-checking load balancer in front. Safe to run again.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB21_DIR:-$HOME/c16-lab21}
source "$here/files/common.sh"
mkdir -p "$base/logs"
cp "$here/files/minicloud.py" "$here/files/common.sh" "$here/files/drill.sh" "$here/files/promote.sh" "$base/"
W=$(winpath "$base")
if [[ ! -f $base/stack.json ]]; then
  echo '{"primary": "http://127.0.0.1:18101", "replica": "http://127.0.0.1:18102", "order_reads": "primary"}' >"$base/cluster.json"
  cat >"$base/lb.json" <<JSON
{"backends": [
  {"name": "api-a", "url": "http://127.0.0.1:18001", "zone": "A"},
  {"name": "api-b", "url": "http://127.0.0.1:18002", "zone": "B"}],
 "health": {"path": "/readyz", "interval_s": 0.5, "timeout_s": 0.4, "unhealthy_threshold": 3, "healthy_threshold": 2}}
JSON
  cat >"$base/stack.json" <<JSON
{"procs": [
 {"name": "db-b", "argv": ["db", "--port", "18102", "--role", "replica"]},
 {"name": "db-a", "argv": ["db", "--port", "18101", "--role", "primary", "--peer", "http://127.0.0.1:18102", "--lag", "0.3"]},
 {"name": "inventory", "argv": ["inventory", "--port", "18201", "--latency-ms", "5"]},
 {"name": "api-a", "argv": ["api", "--port", "18001", "--zone", "A", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-a.jsonl", "--inventory", "http://127.0.0.1:18201"]},
 {"name": "api-b", "argv": ["api", "--port", "18002", "--zone", "B", "--cluster", "$W/cluster.json", "--log", "$W/logs/api-b.jsonl", "--inventory", "http://127.0.0.1:18201"]},
 {"name": "lb", "argv": ["lb", "--port", "18000", "--config", "$W/lb.json"]}]}
JSON
fi
mc stack up --dir "$W"
for _ in $(seq 1 40); do
  n=$(curl -s http://127.0.0.1:18000/lb/status | "$PYTHON" -c 'import sys,json; print(sum(1 for b in json.load(sys.stdin)["backends"].values() if b["healthy"]))' 2>/dev/null || echo 0)
  [[ $n == 2 ]] && break
  sleep 0.5
done
echo "LAB21 ready in $base: zones A and B behind http://127.0.0.1:18000 (healthy backends: $n)"
