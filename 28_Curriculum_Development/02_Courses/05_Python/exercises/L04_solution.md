# C05-L04 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Audit where Brewbase services run (C05-L04 reference solution)."""
from collections import Counter, defaultdict

DEPLOYMENTS = [
    ("web-prod-01", "nginx", 443), ("web-prod-01", "node-exporter", 9100),
    ("web-prod-02", "nginx", 443), ("web-prod-02", "node-exporter", 9100),
    ("orders-prod-01", "orders-api", 8080), ("orders-prod-01", "node-exporter", 9100),
    ("orders-prod-02", "orders-api", 8080), ("orders-prod-02", "debug-agent", 8080),
    ("db-prod-01", "postgres", 5432), ("db-prod-01", "node-exporter", 9100),
    ("db-prod-02", "postgres", 5432), ("cache-prod-01", "redis", 6379),
]
BACKED_UP = {"db-prod-01", "db-prod-02", "web-prod-01"}
STATEFUL = {"postgres", "redis"}

# One pass builds the two lookup tables everything else uses.
by_host = defaultdict(list)          # host -> [service, ...]
by_endpoint = defaultdict(list)      # (host, port) -> [service, ...]
for host, service, port in DEPLOYMENTS:
    by_host[host].append(service)
    by_endpoint[(host, port)].append(service)

print("services per host:")
for host in sorted(by_host):
    print(f"  {host}: {', '.join(sorted(by_host[host]))}")

conflicts = {key: svcs for key, svcs in by_endpoint.items() if len(svcs) > 1}
print("port conflicts:", "; ".join(f"{h}:{p} {sorted(s)}" for (h, p), s in sorted(conflicts.items())) or "none")

no_exporter = sorted(h for h, svcs in by_host.items() if "node-exporter" not in svcs)
print("hosts without node-exporter:", ", ".join(no_exporter) or "none")

stateful_hosts = {host for host, service, _ in DEPLOYMENTS if service in STATEFUL}
print("stateful hosts not backed up:", ", ".join(sorted(stateful_hosts - BACKED_UP)) or "none")

counts = Counter(service for _, service, _ in DEPLOYMENTS)
top3 = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))[:3]
print("most deployed:", ", ".join(f"{s} x{n}" for s, n in top3))
```

Output (CPython 3.13):

```text
services per host:
  cache-prod-01: redis
  db-prod-01: node-exporter, postgres
  db-prod-02: postgres
  orders-prod-01: node-exporter, orders-api
  orders-prod-02: debug-agent, orders-api
  web-prod-01: nginx, node-exporter
  web-prod-02: nginx, node-exporter
port conflicts: orders-prod-02:8080 ['debug-agent', 'orders-api']
hosts without node-exporter: cache-prod-01, db-prod-02, orders-prod-02
stateful hosts not backed up: cache-prod-01
most deployed: node-exporter x4, nginx x2, orders-api x2
```

Acceptance checks (run with CPython 3.13): adding `("web-prod-01", "debug-agent", 443)` and `("cache-prod-01", "node-exporter", 9100)` to the table gives

```text
port conflicts: orders-prod-02:8080 ['debug-agent', 'orders-api']; web-prod-01:443 ['debug-agent', 'nginx']
hosts without node-exporter: db-prod-02, orders-prod-02
stateful hosts not backed up: cache-prod-01
most deployed: node-exporter x5, debug-agent x2, nginx x2
```

## Marking notes

- Two lookup tables built in a single pass (`by_host`, `by_endpoint`); the questions are answered from them, with no nested loop over `DEPLOYMENTS`.
- The conflict key is the tuple `(host, port)`, not just the port: port 9100 appears on many hosts and is not a conflict.
- Set difference (`stateful_hosts - BACKED_UP`) for the backup question; accept an equivalent comprehension, but not a loop with a flag variable.
- Deterministic output: every list is sorted and the top-three sort has the `(-count, name)` tie-breaker. Without it, `nginx` and `orders-api` could swap places.
- `defaultdict` or `setdefault` are both acceptable; `Counter` for the count is expected.
- Accept different wording as long as each fact (hosts, services, conflicts) is present and stable between runs. Reject a solution that hard-codes the answers.
