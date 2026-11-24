---
id: C20-L22
title: "Troubleshooting: the failover that did not fail over"
course: C20
module: C20-M7
lesson_number: 22
status: draft
validated_on: null
level: advanced
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

The k8gb DNS failover lab is running. The primary cluster is stopped. The monitoring dashboard shows the primary as down. But `curl https://brewbase.internal` still returns 200 — from the primary. This lesson starts from that broken state and finds the four injected faults that prevented failover. Each fault is a category of real-world failover failure, not a contrived puzzle. By the end of this lesson you have a diagnostic method for DNS failover failures and a checklist for each fault class.

## 2. Prerequisites

- C20-L20: Health-checked DNS failover
- C20-L21: Cross-cloud DNS failover and a DR test (or the theoretical understanding of health-checked DNS records)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose why a health-checked failover did not trigger using a systematic layered approach
2. Identify and fix health check configuration faults (wrong path, static response)
3. Identify and fix TTL faults (TTL set at the wrong layer, or not respected by clients)
4. Identify and fix connection pool faults (pool not re-resolving DNS after TTL)
5. Identify and fix shared dependency faults (dependency causing both primary and standby to fail)

## 4. Conceptual explanation

### Why failover fails

DNS failover failures fall into four categories:

| Category | Root cause | Symptom |
|---|---|---|
| **Health check fault** | Health check probes a path that returns 200 even when the service is down | Primary marked healthy; failover never triggers |
| **TTL fault** | TTL is longer than expected, or DNS responses are cached by an intermediate resolver that ignores TTL | Failover triggers in DNS, but clients resolve the old IP for minutes or hours |
| **Connection pool fault** | Long-lived connections in the client process are not re-resolved after DNS changes | Some clients serve old IP; new clients resolve correctly |
| **Shared dependency fault** | A dependency shared by primary and standby fails; the standby is promoted but cannot serve requests either | Failover completes; standby returns 503 |

### Layered diagnostic method for DNS failover

```
Layer 1: DNS health check status
  → Is the DNS provider marking the primary unhealthy?
  → If no: health check fault

Layer 2: DNS record resolution
  → Is the DNS record pointing to the standby IP?
  → If no: TTL fault (record updated, clients still have old entry)

Layer 3: Client-side resolution
  → Are clients resolving the new IP?
  → If no: connection pool fault (long-lived connections, in-process cache)

Layer 4: Standby health
  → Is the standby returning 200?
  → If no: shared dependency fault
```

### The four injected faults in this lesson's lab

The broken LAB22 environment has these four faults injected:

**Fault 1 — Health check on wrong path:**
The k8gb Gslb resource health check points to `/static/logo.png` (a static asset that is always served from the CDN cache). The primary web service is down, but the health check passes because the CDN cache serves the static asset.

**Fault 2 — TTL set to 1 hour:**
The CoreDNS zone for `brewbase.internal` has a TTL of 3600 seconds (1 hour). Even when the DNS record is updated after the health check fault is fixed, clients cache the old IP for up to 1 hour.

**Fault 3 — Connection pool `max_lifetime` of 24 hours:**
The orders-api service has a database connection pool with `max_lifetime=86400` seconds (24 hours). After DNS failover, new requests use the new IP, but existing pool connections point to the primary IP — which is unreachable. The orders-api returns 503 for requests that use those connections.

**Fault 4 — Shared Postgres replica:**
Both the primary (cluster-aws) and the standby (cluster-gcp) connect to the same PostgreSQL read replica for reporting queries. When the simulated "primary failure" in the lab also takes down the Postgres replica, both clusters return 503 for reporting endpoints.

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant CLIENT as curl / browser
    participant DNS as CoreDNS\n(k8gb)
    participant CDN as CDN cache
    participant PRIMARY as Primary cluster\n(STOPPED)
    participant STANDBY as Standby cluster
    participant DB as Shared Postgres\n(ALSO DOWN)

    Note over PRIMARY: FAULT 1 — health check probes /static/logo.png
    CDN->>DNS: /static/logo.png returns 200 (cached)
    DNS->>DNS: Primary marked HEALTHY (incorrect)
    
    CLIENT->>DNS: resolve brewbase.internal
    DNS->>CLIENT: 10.100.0.1 (primary — still active)
    CLIENT->>PRIMARY: HTTP request → CONNECTION REFUSED

    Note over DNS: After fixing Fault 1 — primary marked unhealthy
    Note over DNS: FAULT 2 — TTL 3600s; record updated but client caches old IP

    CLIENT->>CLIENT: DNS cache TTL=3600s; still has 10.100.0.1
    CLIENT->>PRIMARY: HTTP request → CONNECTION REFUSED

    Note over CLIENT: After TTL expires / cache flushed — Fault 2 fixed
    Note over CLIENT: FAULT 3 — connection pool holds old connections

    CLIENT->>STANDBY: HTTP request via new IP → 200 (most requests)
    CLIENT->>STANDBY: orders-api request → 503 (pool connections → old IP)

    Note over STANDBY: FAULT 4 — shared Postgres replica is down
    STANDBY->>DB: reporting query → CONNECTION REFUSED → 503
```

## 6. Real-world engineering examples

**The health check that passed for 48 minutes after the service was down:** A team's health check for an API service pointed to `/version` — a path that returned a hardcoded JSON string with no database call. The API service's database connection pool exhausted. The API started returning 500 for every real request. But `/version` continued to return 200. The health check never triggered failover. Customers saw 500 errors for 48 minutes while the monitoring showed "healthy." The fix: health check path changed to `/health/ready` which queries the database.

**The 1-hour TTL that made the postmortem awkward:** During a planned failover test, the DNS record was updated within 2 minutes of the primary failing. But DNS TTL was 3600 seconds — set by the networking team "to reduce DNS load." Customer traffic continued to reach the failed primary for 51 more minutes. The team counted the incident as "2-minute RTO" in the postmortem. The actual time-to-resolution was 53 minutes. Post-incident: TTL lowered to 60 seconds and documented in the runbook.

**The connection pool that caused "partial failover":** After a successful DNS failover, the team observed that 15% of API requests were still failing. Investigation: the API process had a connection pool with `max_lifetime=24h`. Connections established before the failover were still using the old IP. The API process itself was not restarted. Fix: `max_lifetime` lowered to 300 seconds and `connection_check_interval` added. When this was deployed, the remaining 15% of failures resolved within 5 minutes.

**The shared database that proved the multi-cloud design was not independent:** A company's AWS primary and GCP standby both connected to the same managed database (hosted in AWS). During an AWS-side simulation, the database was unreachable from both clouds. The GCP standby was promoted but immediately returned 503 — it could not reach the database either. The multi-cloud resilience design had a critical assumption buried in the architecture: the database was single-cloud. Post-incident: the architecture was revised to either use multi-cloud database replication or accept that reporting features (which used the shared replica) would be unavailable during an AWS failure.

## 7. Technical demonstration

```bash
# --- Setup: deploy the broken LAB22 environment ---
bash labs/LAB22_failover_broken/setup_broken_state.sh

# This deploys:
# - Brewbase web on cluster-aws (primary) and cluster-gcp (standby)
# - k8gb with failover strategy
# - 4 injected faults (see above)

# --- Confirm: system appears healthy ---
curl -s https://brewbase.internal/health  # → 200 (from primary)
curl -s https://brewbase.internal/health  # → 200 (from primary)

# --- Stop the primary ---
kubectl --context kind-cluster-aws scale deployment web -n brewbase --replicas=0
echo "Primary stopped at: $(date)"

# Wait 60 seconds
sleep 60

# --- Observe: failover has NOT occurred ---
curl -s https://brewbase.internal/health  # still 200?? (from primary???)
dig brewbase.internal +short              # still primary IP?

# --- LAYER 1: Diagnose health check status ---
# Check which endpoint k8gb thinks is healthy
kubectl --context kind-cluster-aws get gslb brewbase-web -n brewbase -o yaml | \
  grep -A 20 "status:"

# Expected (broken): primary shows Healthy despite replicas=0
# Root cause: health check path is /static/logo.png (CDN-cached)

# FIX 1: Update the Gslb resource to probe /health instead
kubectl --context kind-cluster-aws patch gslb brewbase-web -n brewbase --type=merge \
  -p '{"spec":{"strategy":{"healthCheck":{"path":"/health"}}}}'

# Wait for health check to trigger failover (3 × 10s = 30s)
sleep 40
dig brewbase.internal +short  # should now show standby IP

# --- LAYER 2: Diagnose TTL ---
# If DNS record is updated but dig still shows primary IP:
dig brewbase.internal +short  # primary IP still cached?

# Check the CoreDNS TTL for this zone
kubectl --context kind-cluster-aws get configmap -n kube-system coredns -o yaml | \
  grep -A 5 "brewbase.internal"
# Expected (broken): TTL 3600

# FIX 2: Update CoreDNS zone TTL
kubectl --context kind-cluster-aws edit configmap -n kube-system coredns
# Change: $TTL 3600 → $TTL 60

# Flush local DNS cache (Linux)
sudo systemd-resolve --flush-caches
# OR force fresh resolution:
dig @localhost brewbase.internal +short  # bypass cache

# --- LAYER 3: Diagnose connection pool ---
# If some requests succeed but orders-api returns 503:
curl -s https://brewbase.internal/api/orders  # → 503?
curl -s https://brewbase.internal/            # → 200

# Check orders-api pool config
kubectl --context kind-cluster-gcp exec -n brewbase \
  $(kubectl --context kind-cluster-gcp get pod -n brewbase -l app=orders-api -o name | head -1) \
  -- env | grep -i pool
# Expected (broken): DB_POOL_MAX_LIFETIME=86400

# Check which IP orders-api is connecting to
kubectl --context kind-cluster-gcp exec -n brewbase \
  $(kubectl --context kind-cluster-gcp get pod -n brewbase -l app=orders-api -o name | head -1) \
  -- ss -tn | grep :5432
# Expected (broken): some connections still to primary DB IP

# FIX 3: Restart orders-api to clear the connection pool
kubectl --context kind-cluster-gcp rollout restart deployment/orders-api -n brewbase
# AND fix the config:
kubectl --context kind-cluster-gcp set env deployment/orders-api -n brewbase \
  DB_POOL_MAX_LIFETIME=300

# --- LAYER 4: Diagnose shared dependency ---
# If reporting endpoints return 503 on standby:
curl -s https://brewbase.internal/api/reports  # → 503?

# Check what error the standby sees
kubectl --context kind-cluster-gcp logs -n brewbase \
  -l app=reports-api --tail=20 | grep -i "error\|connection"
# Expected (broken): "dial tcp <postgres-ip>:5432: connect: connection refused"

# Check where the Postgres replica is running
kubectl --context kind-cluster-gcp get configmap -n brewbase db-config -o yaml | \
  grep -i "replica\|replica_host"
# Expected (broken): REPLICA_HOST points to cluster-aws (the failed provider!)

# FIX 4a (immediate): Disable reporting on standby (accept feature degradation)
kubectl --context kind-cluster-gcp set env deployment/reports-api -n brewbase \
  REPORTING_ENABLED=false

# FIX 4b (permanent): Replicate Postgres to GCP and update REPLICA_HOST
# (This requires L13 database portability work — out of scope for this lab)

# --- Verify all faults fixed ---
curl -s https://brewbase.internal/health        # → 200 from standby
curl -s https://brewbase.internal/api/orders    # → 200
curl -s https://brewbase.internal/api/reports   # → 503 (acceptable: feature disabled)
dig brewbase.internal +short                    # → standby IP
```

## 8. Hands-on lab

See [labs/LAB22_failover_broken/README.md](../labs/LAB22_failover_broken/README.md).

**Setup:** A broken Brewbase DNS failover environment with four injected faults. The primary cluster is stopped but failover does not complete correctly.

**Goal:** Diagnose and fix all four faults using the layered method. Document the root cause and fix for each fault. Write a post-incident report with a timeline, root cause for each fault, and a runbook update that would prevent each fault from recurring.

**Success criteria:**
- All four faults identified and documented with root cause
- Faults 1, 2, 3 fixed; Fault 4 mitigated (reporting disabled on standby, permanent fix documented)
- Post-incident report written
- Updated failover runbook includes: health check path validation, TTL pre-check, connection pool restart step, shared dependency isolation check

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Checking only one diagnostic layer | Fault 1 found and fixed; Fault 2 not found because "it's working now" | Always run all four layers before closing the incident |
| Flushing only local DNS cache | dig shows new IP, but browser/application still uses old IP | Application-level DNS caching and connection pools are separate from OS DNS cache |
| Restarting only the failed service | Connection pool fault persists after restart if `max_lifetime` is not also fixed | Fix the config and restart; a restart without the config fix will recur after `max_lifetime` |
| Treating shared dependency as "out of scope" | Standby is promoted but cannot serve; incident remains open | The shared dependency must be identified and mitigated as part of the DR design |

## 10. Best practices

1. **Test health checks with real service failure** — shut down the backing database and verify the health check path returns non-200; if it doesn't, the check is wrong.
2. **Check TTL before every planned failover** — a TTL check takes 10 seconds; a 1-hour TTL during failover takes 1 hour to resolve.
3. **Set connection pool `max_lifetime` to match TTL** — 60-second TTL with 60-second `max_lifetime` means no request uses a stale connection for more than 60 seconds after failover.
4. **Document every shared dependency in the DR runbook** — not as a risk to investigate later, but with an explicit "this will fail during a provider outage; mitigation is [X]" for each one.
5. **Run a full DR test before every major release** — a DR test after each major release catches new shared dependencies introduced by feature work.

## 11. Knowledge check

1. A health check for an HTTP service points to `/static/logo.png`. After the web service's application tier fails, the health check returns 200. This is because:
   a) The k8gb health check does not check HTTP status codes
   b) A CDN or reverse proxy caches and serves the static asset even when the application tier is down
   c) The health check requires three consecutive failures before marking unhealthy
   d) The TTL prevents the health check result from propagating immediately

2. After fixing the health check fault, DNS records are updated but clients still reach the primary. The most likely cause is:
   a) The health check is still running
   b) The DNS TTL has not expired and clients have cached the old record
   c) The standby cluster is not ready
   d) k8gb has not propagated the record change

3. After DNS failover, 15% of API requests still fail. The most likely cause is:
   a) The standby cluster is running at 85% capacity
   b) Long-lived connections in the application's connection pool are still routed to the primary IP
   c) The DNS TTL has not expired for 15% of clients
   d) The CDN is still routing 15% of traffic to the primary

4. During a failover, the standby is promoted and DNS resolves to the standby IP, but all reporting endpoints return 503. The most likely cause is:
   a) The standby cluster has insufficient capacity to handle reporting queries
   b) The reporting service shares a dependency (such as a Postgres replica) that is hosted in the failed provider
   c) The reporting service was not deployed to the standby cluster
   d) The standby's health check probes the reporting endpoint

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a "failover readiness checklist" for Brewbase based on the four faults in this lesson. The checklist must be runnable before every DR test and before any real failover, and each item must have a "pass" and "fail" criterion.
2. For Fault 4 (shared Postgres replica), write the architecture decision record (ADR) for the tradeoff: (a) replicate the Postgres read replica to both providers (higher cost, true independence), or (b) accept that reporting is unavailable during a primary provider outage (lower cost, known limitation). The ADR must include context, options, decision, and consequences.
3. Write the post-incident report for this lab: timeline, root cause for each fault, impact (what a real user would have experienced), and runbook updates required.

## 13. Lesson summary

DNS failover failures fall into four categories: health check faults (wrong path, CDN bypass), TTL faults (record updated but clients cache old IP), connection pool faults (long-lived connections not re-resolving), and shared dependency faults (standby cannot serve because a shared dependency is unavailable). The diagnostic method is layered: check health check status, then DNS record resolution, then client-side resolution, then standby health. Fix each layer in order. Test health checks with real service failure — stop the application and verify the check returns non-200. Set TTL to 60 seconds and verify it before every planned failover. Set connection pool `max_lifetime` to match the TTL. Document every shared dependency in the DR runbook with an explicit mitigation.

## 14. Further learning

- [AWS Route 53 health check types](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/health-checks-types.html) — HTTP, HTTPS, TCP, string match
- [k8gb troubleshooting guide](https://www.k8gb.io/docs/troubleshooting.html) — GSLB status, health check debugging
- [DNS debugging with dig](https://www.cloudflare.com/learning/dns/dns-records/dig-command/) — TTL, authoritative vs cached, +short vs full output
- [Database connection pool best practices](https://brandur.org/postgres-connections) — `max_lifetime`, `connection_check_interval`, pool sizing
