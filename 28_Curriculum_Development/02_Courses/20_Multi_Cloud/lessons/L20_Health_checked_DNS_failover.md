---
id: C20-L20
title: "Health-checked DNS failover"
course: C20
module: C20-M7
lesson_number: 20
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

DNS is the simplest global load balancer available: change a DNS record and traffic shifts to a new destination within the record's TTL. Health-checked DNS failover automates that change — when a health check detects that the primary is down, the DNS record is updated to point to the standby, without human intervention. This lesson builds that system for Brewbase across two local kind clusters using k8gb, then measures how long failover actually takes with different TTL values.

## 2. Prerequisites

- C20-L19: Resilience across regions and providers
- C20-L14: Multi-cluster management and federation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain DNS failover mechanics: health checks, routing policies, TTL and resolver caching
2. Build DNS-based global load balancing for Brewbase across two local clusters
3. Measure failover time end to end and relate it to TTL, health check interval, and client behaviour
4. Decide when DNS failover is sufficient and when an anycast or global load balancer is needed

## 4. Conceptual explanation

### DNS failover mechanics

**Health check:** A periodic probe (HTTP GET, TCP, ICMP) sent from the DNS provider to the service's endpoint. If the probe fails N consecutive times (the failure threshold), the endpoint is marked unhealthy.

**Failover routing:** When the primary endpoint is unhealthy, the DNS provider changes the record to point to the standby endpoint.

**TTL (Time to Live):** The number of seconds a DNS resolver caches the record before re-querying. A TTL of 60 means that after the DNS record changes, up to 60 seconds of traffic may still go to the old IP from resolvers that cached the old value.

**Total failover time (worst case) = health check interval × failure threshold + TTL + client reconnect time**

Example:
- Health check interval: 10 seconds
- Failure threshold: 3 consecutive failures
- TTL: 60 seconds
- Client reconnect: 5 seconds

Worst-case failover: (10 × 3) + 60 + 5 = **95 seconds**

### Routing policies

| Policy | Behaviour | Use case |
|---|---|---|
| **Failover** | Primary gets all traffic; standby only when primary is unhealthy | Active-passive DR |
| **Weighted** | Traffic split by weight (e.g., 70/30) | A/B testing, gradual migration |
| **Latency** | Routes to the endpoint with lowest RTT for the user's location | Multi-region performance optimisation |
| **Geolocation** | Routes by user's geographic location | Data residency, regional compliance |
| **Multi-value** | Returns multiple healthy IPs; client picks one | Simple load distribution |

### k8gb: Kubernetes-based global load balancing

k8gb (Kubernetes Global Balancer) is a CNCF Sandbox project that implements DNS-based global load balancing for Kubernetes. It:
1. Watches `Ingress` or `DNSEndpoint` resources on member clusters
2. Monitors service health via Kubernetes readiness probes
3. Updates DNS records (via ExternalDNS + a DNS provider) when service health changes

k8gb uses a distributed architecture: each cluster runs its own k8gb controller that monitors local services and publishes health to a shared store (CoreDNS or external DNS).

```yaml
# Gslb resource for Brewbase web
apiVersion: k8gb.absa.oss/v1beta1
kind: Gslb
metadata:
  name: brewbase-web
  namespace: brewbase
spec:
  ingress:
    rules:
      - host: brewbase.internal
        http:
          paths:
            - path: /
              backend:
                service:
                  name: web
                  port:
                    number: 80
  strategy:
    type: failover
    primaryGeoTag: eu-west     # cluster-aws is primary
    splitBrainThresholdSeconds: 300
```

### When DNS failover is sufficient vs when you need anycast

**DNS failover is sufficient when:**
- Failover time of 30–120 seconds is acceptable (RTO = minutes)
- Clients can handle a brief connection interruption and reconnect
- Traffic is primarily TCP-based (HTTP, HTTPS) where clients retry on connection failure

**DNS failover is NOT sufficient when:**
- RTO = seconds (use anycast or a global load balancer like Cloudflare Load Balancing, AWS Global Accelerator)
- UDP-heavy traffic (DNS failover cannot reroute mid-flow UDP sessions)
- Clients cache DNS results aggressively and do not respect TTL (some mobile clients, some connection pools)

**Anycast global load balancers** (AWS Global Accelerator, Cloudflare Load Balancing, GCP Cloud Anycast) operate at the network layer: the same IP is advertised from multiple PoPs. When a PoP fails, BGP withdraws the route and traffic is rerouted at the network layer within seconds — no DNS change, no TTL wait.

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant CLIENT as Browser/client
    participant DNS as k8gb DNS\n(CoreDNS)
    participant HC as Health check\n(probe)
    participant P as Primary cluster\n(cluster-aws)
    participant S as Standby cluster\n(cluster-gcp)

    HC->>P: HTTP GET /health every 10s
    P->>HC: 200 OK (healthy)
    
    CLIENT->>DNS: resolve brewbase.internal (TTL=60)
    DNS->>CLIENT: 10.100.0.1 (primary IP)
    CLIENT->>P: HTTP request

    Note over P: Primary cluster stops

    HC->>P: HTTP GET /health (3 consecutive failures, 30s)
    HC->>DNS: Mark primary unhealthy
    DNS->>DNS: Update record: 10.100.0.1 → 10.200.0.1

    CLIENT->>DNS: resolve brewbase.internal (after TTL expires, ~60s)
    DNS->>CLIENT: 10.200.0.1 (standby IP)
    CLIENT->>S: HTTP request → success
```

## 6. Real-world engineering examples

**The 11-minute failover:** A startup claimed their DNS failover RTO was "under 2 minutes." During a production failover test, the actual failover took 11 minutes. Investigation: health check interval was 30 seconds, failure threshold was 5 (not 3), and TTL was 300 seconds (not 60). Total worst case: (30 × 5) + 300 = 450 seconds = 7.5 minutes. The actual failover was even longer because some clients had cached the DNS response for longer than the TTL (a common problem with mobile DNS resolvers that extend TTLs). The team had never measured the actual failover time — they had only calculated the theoretical minimum.

**The connection pool that never re-resolved:** A backend service's connection pool had a `max_lifetime` of 24 hours. After a DNS failover, new connections used the new IP. But existing connections in the pool lived for up to 24 hours pointing to the failed primary. The service appeared to work (new requests succeeded) but some requests failed (routed to the old IP via the stale pool connection). Fix: set `max_lifetime` to 10 minutes (1 TTL period) and `connection_check_interval` to 60 seconds.

**The TTL that was too low:** An e-commerce site set DNS TTL to 10 seconds for fast failover. During a major product launch, the DNS resolver load increased dramatically — millions of clients re-querying every 10 seconds instead of every 60 seconds. The DNS service became a bottleneck. The load increase was 6× expected. Post-incident: use 60-second TTL normally; lower to 10 seconds only in the 30-minute window before a planned failover, then raise it back.

## 7. Technical demonstration

```bash
# Install k8gb on both kind clusters
helm repo add k8gb https://www.k8gb.io
helm repo update

# Install on cluster-aws (primary)
helm install k8gb k8gb/k8gb \
  --namespace k8gb --create-namespace \
  --kube-context kind-cluster-aws \
  --set k8gb.clusterGeoTag=eu-west \
  --set k8gb.extGslbClusters=k8gb-dns.cluster-gcp.svc.cluster.local \
  --set k8gb.dnsZone=brewbase.internal

# Install on cluster-gcp (standby)
helm install k8gb k8gb/k8gb \
  --namespace k8gb --create-namespace \
  --kube-context kind-cluster-gcp \
  --set k8gb.clusterGeoTag=ap-south \
  --set k8gb.extGslbClusters=k8gb-dns.cluster-aws.svc.cluster.local \
  --set k8gb.dnsZone=brewbase.internal

# Deploy Brewbase web on both clusters
kubectl --context kind-cluster-aws apply -f labs/LAB20_dns_failover/k8s/
kubectl --context kind-cluster-gcp apply -f labs/LAB20_dns_failover/k8s/

# Create Gslb resource on cluster-aws (primary)
kubectl --context kind-cluster-aws apply -f - << 'EOF'
apiVersion: k8gb.absa.oss/v1beta1
kind: Gslb
metadata:
  name: brewbase-web
  namespace: brewbase
spec:
  ingress:
    rules:
      - host: brewbase.internal
        http:
          paths:
            - path: /
              backend:
                service:
                  name: web
                  port:
                    number: 80
  strategy:
    type: failover
    primaryGeoTag: eu-west
    splitBrainThresholdSeconds: 300
EOF

# --- Measure failover time ---
TTL=60   # Set in CoreDNS

# Start a continuous resolution probe
watch -n 1 "dig @localhost brewbase.internal +short"

# In another terminal: record the timestamp
START=$(date +%s)

# Stop the primary cluster's web service
kubectl --context kind-cluster-aws scale deployment web -n brewbase --replicas=0
echo "Primary stopped at: $(date)"

# Watch the DNS change (in the watch terminal above)
# Record when the resolution changes to the standby IP

# Calculate failover time
# END=$(date +%s when change observed)
# FAILOVER_TIME=$((END - START))
# echo "Failover time: $FAILOVER_TIME seconds"

# --- Test with different TTLs ---
for TTL in 10 30 60 300; do
  echo "=== Testing with TTL=$TTL ==="
  # Update CoreDNS TTL config
  # Restart primary, wait for it to be healthy
  # Stop primary again
  # Measure failover time
done
```

## 8. Hands-on lab

See [labs/LAB20_dns_failover/README.md](../labs/LAB20_dns_failover/README.md).

**Goal:** Install k8gb on two kind clusters, deploy Brewbase web on both, configure health-checked DNS failover, stop the primary cluster, and measure the actual failover time. Repeat with different TTLs (10, 30, 60, 300 seconds) and record the results in a table.

**Success criteria:**
- DNS record changes from primary to standby IP when primary web pods stop
- Failover time measured and recorded for 4 TTL values
- Written explanation of the relationship between TTL, health check interval, failure threshold, and measured failover time
- Written description of the scenario where DNS failover is insufficient and anycast would be needed

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Health check on a static path | Service degraded but health check still passes | Health check path must reflect real service health (database connectivity, queue connectivity) |
| Long TTL at failover time | Failover takes much longer than expected | Lower TTL 30 minutes before any planned failover; automate TTL lowering in the failover runbook |
| Connection pool never re-resolving | Some requests fail after failover | Set `max_lifetime` on connection pools to match the TTL; test with long-lived connections |
| k8gb split-brain during test | Both clusters claim to be primary | Set `splitBrainThresholdSeconds` ≥ 60; ensure cluster health check is reliable |

## 10. Best practices

1. **Set TTL to 60 seconds for DNS-based failover** — 60 seconds balances failover speed (acceptable for most RTO targets) and DNS resolver load.
2. **Health check the right path** — `/health` returning 200 while the database is down is useless; health check should verify end-to-end functionality (can the service connect to its dependencies?).
3. **Lower TTL 30 minutes before planned failovers** — planned failovers (maintenance, DR tests) should lower TTL well before the switch; emergency failovers cannot wait.
4. **Measure failover time in DR tests** — the worst-case calculation is a minimum; actual failover is usually longer due to client-side TTL extension.
5. **Set connection pool max_lifetime to match TTL** — a connection pool that holds connections longer than the TTL will keep routing to the old IP after failover.

## 11. Knowledge check

1. With a DNS health check interval of 30 seconds, failure threshold of 3, and TTL of 60 seconds, the worst-case failover time is:
   a) 60 seconds
   b) 90 seconds
   c) 150 seconds
   d) 180 seconds

2. A service's HTTP health check passes even when the database is down. This is a problem because:
   a) The health check will consume too many resources
   b) The DNS failover will not trigger when the database fails, because the health check still passes, even though the service cannot serve requests that need the database
   c) The DNS TTL will be extended automatically
   d) k8gb will mark the service as unhealthy for a different reason

3. DNS failover is NOT sufficient (use anycast instead) when:
   a) The TTL is 60 seconds
   b) The required RTO is under 5 seconds
   c) The service has two active clusters
   d) The health check interval is 10 seconds

4. A connection pool with `max_lifetime=24h` after a DNS failover will:
   a) Immediately reconnect all connections to the new IP
   b) Continue using existing connections to the old IP for up to 24 hours; only new connections use the new IP
   c) Fail all requests until `max_lifetime` expires
   d) Automatically follow the DNS change without reconnecting

**Answers:** 1-c (30×3 + 60 = 150), 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a failover measurement table from the lab: for each TTL value tested (10, 30, 60, 300 seconds), record the health check interval, failure threshold, calculated worst case, and measured actual failover time. Explain why the measured time may differ from the calculated worst case.
2. Write the failover runbook for Brewbase: (a) pre-failover steps (verify standby is healthy, lower TTL 30 min before), (b) failover trigger criteria (which metric or alert triggers failover?), (c) failover execution steps, (d) validation criteria (how do you know the failover succeeded?), (e) rollback procedure.
3. Research AWS Route 53 health checks. What is the minimum check interval? What are the difference between HTTP, HTTPS, and TCP checks? How do string match checks work?

## 13. Lesson summary

Health-checked DNS failover works by updating a DNS record when a health check detects the primary is unhealthy. Total failover time = (health check interval × failure threshold) + TTL + client reconnect. Set TTL to 60 seconds for DNS-based failover. Health checks must test real service health, not a static path. Connection pools with long `max_lifetime` will keep routing to the old IP after a DNS change — set `max_lifetime` to match TTL. DNS failover is sufficient for RTO in minutes; for RTO in seconds, use anycast or a global load balancer. k8gb implements Kubernetes-native DNS-based global load balancing across multiple clusters. Measure actual failover time in DR tests — the worst-case calculation is a minimum.

## 14. Further learning

- [k8gb documentation](https://www.k8gb.io/docs/) — Gslb resource, strategy configuration, ExternalDNS integration
- [AWS Route 53 routing policies](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy.html) — failover, weighted, latency, geolocation
- [AWS Global Accelerator](https://aws.amazon.com/global-accelerator/) — anycast global load balancing
- [Cloudflare Load Balancing](https://developers.cloudflare.com/load-balancing/) — DNS-based and anycast options
- [DNS TTL guide](https://www.cloudflare.com/learning/dns/glossary/dns-ttl/) — TTL mechanics and best practices
