# C16-L23 Troubleshooting: the failover that did not happen: reference solution

The script below was run on 2026-11-13 on the author's machine (Windows, Git Bash, CPython 3.13) and printed the numbers shown. The cloud-specific statements are general; check the current documentation of your provider for the minimum probe interval and the exact health-check options.

## Part 1: the arithmetic (`review.py`)

```python
CONFIGS = [
    {"name": "web",           "path": "/",       "interval": 30, "timeout": 5, "unhealthy": 3,  "healthy": 1},
    {"name": "orders-api",    "path": "/readyz", "interval": 5,  "timeout": 2, "unhealthy": 2,  "healthy": 3},
    {"name": "inventory-api", "path": "/readyz", "interval": 10, "timeout": 5, "unhealthy": 10, "healthy": 10},
]
for c in CONFIGS:
    print(f"{c['name']:14} detection {c['interval'] * c['unhealthy']:4d} s   rejoin {c['interval'] * c['healthy']:4d} s")

def dns_recovery(detect, ttl, extra, change=0):
    return detect + change + ttl + extra

print("DNS now      :", dns_recovery(30 * 3, 300, 60), "s")
print("DNS proposed :", dns_recovery(10 * 2, 30, 60), "s")
```

```text
web            detection   90 s   rejoin   30 s
orders-api     detection   10 s   rejoin   15 s
inventory-api  detection  100 s   rejoin  100 s
DNS now      : 450 s
DNS proposed : 110 s
```

## Part 2: review

| Service | Problem | Symptom it produces | Change |
|---|---|---|---|
| `web` | Probe on `/` of a static site is fine for liveness, but detection takes 90 s and a healthy threshold of 1 lets a flapping instance rejoin after a single success | A failed web server serves errors to a third or half of visitors for up to 90 s; a flaky one is in and out | Interval 10 s, unhealthy 3 (30 s), healthy 2 (20 s rejoin); keep `/` only if "the file server answers" is the right meaning of healthy for a static site |
| `orders-api` | `/readyz` checks `inventory-api` as well as the database | When inventory fails, every `orders-api` instance reports not ready, the balancer removes them all, and orders stop completely: a partial failure becomes a total one | Make `/readyz` check only what an order cannot be served without (the database); handle inventory failure by graceful degradation (accept the order, mark the reservation pending). Keep 5 s x 2 = 10 s detection |
| `inventory-api` | Healthy threshold 10 at a 10 s interval: 100 s to rejoin, and 100 s detection | After every blip a recovered instance waits 100 s before taking traffic, so capacity stays low; failed instances take 100 s to remove | Interval 5 s, unhealthy 3 (15 s), healthy 3 (15 s) |

Argument about `orders-api`: a readiness probe that fails when an optional dependency fails multiplies the failure across all instances, so the dependency failure becomes a total outage; keep the probe shallow (the database) and degrade for inventory.

## Part 3: DNS failover

Formula (section 4.4): recovery = detection + record change + TTL + extra client caching.

- Now: 30 s x 3 = 90 s detection + 300 s TTL + 60 s extra caching = **450 s (7.5 minutes)**, ignoring the time to change the record.
- Proposed: probe interval 10 s with 2 failures (20 s) + TTL 30 s + 60 s extra = **110 s, below two minutes.** Cost of the change: a 30-second TTL multiplies the DNS query volume to the authoritative servers (and the DNS bill if it is charged per query), makes the record more dependent on the DNS provider's availability, and the 10 s x 2 probe is more likely to flap (use a healthy threshold of at least 2 and confirm with a second probe location). The 60 seconds of extra client caching remains a risk: measure it with real clients. A load balancer or traffic-management layer that moves traffic without a DNS change avoids most of the TTL term.

## Part 4: a prevention rule (checkable)

"Every load-balancer health check in the repository must probe a path that ends in `/readyz`, must declare `interval_s`, `unhealthy_threshold` and `healthy_threshold`, must have `interval_s x unhealthy_threshold` of at most 30 seconds and `healthy_threshold` of at least 2; no code path that reads an order after writing it may use a replica; and the release pipeline runs the zone-loss drill and fails the build when more than 5 percent of requests fail or any stale read is seen."

A script can test the first three conditions from the configuration files, a code search can flag replica reads in read-after-write flows (needs a review for the context), and the drill is the test for the rest. That rule would have caught all three of the lab's faults: the path `/`, the 20-second detection, and the replica reads.

## Marking notes

| Criterion | Full marks |
|---|---|
| Script | Prints 90/30, 10/15 and 100/100 and the DNS figures; the document quotes them |
| Reviews | A specific setting named for each service and a changed set of values with a recomputed detection time |
| Cascade | Identifies that all `orders-api` instances are removed when inventory fails, and fixes `/readyz` plus degradation |
| DNS | 450 s with every term named; a proposal under 120 s with a cost |
| Prevention rule | Contains numbers or conditions a script can test |

Common faults: reporting only the interval; forgetting that the healthy threshold also delays recovery; "fixing" the cascade by making the probe deeper; a DNS proposal that lowers the TTL but leaves detection at 90 s (that gives 90 + 30 + 60 = 180 s, not below 120).
