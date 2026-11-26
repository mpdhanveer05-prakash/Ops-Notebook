---
id: C26-L17
title: "Scalability and performance models"
course: C26
module: C26-M4
lesson_number: 17
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 120
---

## 1. Lesson introduction

Before you can say a system "scales," you need a model for how it behaves under load. Three laws describe system throughput and scalability: Little's Law (queuing theory fundamentals), Amdahl's Law (the limits of parallelism), and the Universal Scalability Law (what actually happens when you add nodes). These models let you predict bottlenecks before hitting them. This lesson also covers KEDA — Kubernetes Event-Driven Autoscaling — which scales pods based on queue depth, Kafka lag, or any metric, rather than just CPU.

## 2. Prerequisites

- C26-L16: High availability and failure domains
- C15-L14: Kubernetes HPA and resource management
- C26-L10: Apache Kafka with KRaft (for KEDA Kafka trigger)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply Little's Law to calculate concurrency, throughput, and latency relationships
2. Explain Amdahl's Law and the Universal Scalability Law and what they predict about scaling limits
3. Configure KEDA to autoscale workers based on Kafka consumer lag or RabbitMQ queue depth
4. Identify the system bottleneck using these models given observed metrics

## 4. Conceptual explanation

### Little's Law

Little's Law is the fundamental equation of queuing theory:

```
L = λ × W

Where:
  L = average number of requests in the system (concurrency)
  λ = average arrival rate (requests per second)
  W = average time a request spends in the system (latency, seconds)
```

**Example — Brewbase orders-api:**
- Average arrival rate: λ = 500 requests/second
- Average latency: W = 100ms = 0.1 seconds
- Concurrency: L = 500 × 0.1 = 50 concurrent requests in-flight

This means you need at least 50 goroutines/threads/connections to handle this load. If your thread pool has only 20 threads, they all become occupied and new requests queue (waiting) — latency rises.

**Using Little's Law to find the bottleneck:**

If latency suddenly increases from 100ms to 500ms but arrival rate is unchanged:
- Old concurrency: L = 500 × 0.1 = 50
- New concurrency: L = 500 × 0.5 = 250

Something is holding requests in the system longer — a slow dependency, a database query that slowed, a downstream service timing out. The model tells you to look for what increased W (hold time).

**Throughput capacity:**

The maximum throughput a system can sustain is bounded by its bottleneck resource:

```
max_throughput = concurrency / service_time

If service_time (average time for one worker to handle one request) = 50ms
And concurrency (workers/threads) = 50
Then max_throughput = 50 / 0.050 = 1,000 requests/second
```

If arrival rate exceeds max_throughput, the queue grows unboundedly — the system is overloaded.

### Amdahl's Law

Amdahl's Law predicts the maximum speedup from parallelism:

```
Speedup(N) = 1 / (S + (1-S)/N)

Where:
  N = number of parallel processors/workers
  S = fraction of work that is serial (cannot be parallelised)
```

```python
def amdahls_speedup(N: int, serial_fraction: float) -> float:
    """
    serial_fraction: 0.0 = fully parallel, 1.0 = fully serial
    """
    return 1 / (serial_fraction + (1 - serial_fraction) / N)

# Example: 10% of the work is serial (serial_fraction = 0.10)
for N in [1, 2, 4, 8, 16, 32, 64, 128]:
    print(f"N={N}: speedup={amdahls_speedup(N, 0.10):.2f}x")

# Output:
# N=1:   speedup=1.00x
# N=2:   speedup=1.82x
# N=4:   speedup=3.08x
# N=8:   speedup=4.71x
# N=16:  speedup=6.40x
# N=32:  speedup=7.80x
# N=64:  speedup=8.74x
# N=128: speedup=9.33x
# Maximum at N→∞: speedup = 1/S = 10x (if 10% serial)
```

**Implication:** If 20% of your work is serial, adding infinite nodes gets you at most 5× speedup. The serial fraction is the ceiling.

For distributed systems, the serial fraction is often: leader election time, the sequential parts of a consensus round, or any single-threaded coordinator.

### Universal Scalability Law

The USL extends Amdahl's Law with a third term — **coherency cost**: the cost of keeping distributed state consistent as you add nodes.

```
Speedup(N) = N / (1 + σ(N-1) + κ·N(N-1))

Where:
  σ = contention coefficient (time waiting for serial work)
  κ = coherency coefficient (cost of keeping N nodes in sync)
```

For small N, contention dominates. For large N, coherency cost grows as O(N²) — adding nodes eventually makes throughput worse:

```
USL with high coherency cost (κ=0.01):
N=1:   throughput = 1.00
N=2:   throughput = 1.84
N=4:   throughput = 2.98
N=8:   throughput = 3.76
N=16:  throughput = 3.42  ← DECREASING!
N=32:  throughput = 2.21
```

**What this means for distributed systems:** Distributed consensus (Raft, Paxos) has a coherency cost — every write requires quorum agreement. Adding more replica nodes increases the number of nodes that must agree, eventually degrading throughput. This is why Raft clusters are typically 3 or 5 nodes, never 20.

**Identifying your model:**
- If throughput scales linearly with nodes: low σ, low κ — well-parallelised system
- If throughput plateaus: σ > 0 — serial bottleneck (Amdahl)
- If throughput decreases after a peak: κ > 0 — coherency cost (USL)

### KEDA — Kubernetes Event-Driven Autoscaling

Kubernetes HPA scales pods based on CPU or memory. KEDA scales based on external signals: Kafka consumer lag, RabbitMQ queue depth, Prometheus metrics, Cron schedules, or dozens of other triggers.

**KEDA for Kafka consumer lag:**

```yaml
apiVersion: keda.sh/v1alpha1
kind: ScaledObject
metadata:
  name: order-processor-scaler
  namespace: brewbase
spec:
  scaleTargetRef:
    name: order-processor          # Deployment to scale
  pollingInterval: 15              # Check lag every 15 seconds
  cooldownPeriod:  60              # Wait 60s after scaling down before scaling down again
  minReplicaCount: 1               # Never scale below 1
  maxReplicaCount: 20              # Never scale above 20 (partition count)
  triggers:
    - type: kafka
      metadata:
        bootstrapServers: kafka.brewbase:9092
        consumerGroup: order-processor
        topic: order-events
        lagThreshold: "100"        # scale up if lag per partition > 100 messages
        activationLagThreshold: "5"
```

**How KEDA calculates target replicas:**
```
target_replicas = ceil(total_lag / lagThreshold)
                = ceil(1500 messages / 100 messages per replica)
                = 15 replicas
```

If `total_lag = 1500` messages across all partitions, KEDA scales to 15 workers.

**KEDA for RabbitMQ queue depth:**

```yaml
triggers:
  - type: rabbitmq
    metadata:
      host: amqp://user:pass@rabbitmq.brewbase:5672/
      queueName: order-processing
      mode: QueueLength
      value: "50"               # 1 worker per 50 messages in queue
```

**KEDA scale-to-zero:**

KEDA can scale deployments to zero replicas (no pods running) when there is no work:

```yaml
minReplicaCount: 0              # allow scale to zero
activationLagThreshold: "5"    # don't scale up for < 5 messages (avoid thrash)
```

This is useful for batch job workers, development environments, and event-driven workers that only need to run when messages arrive.

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api (producer)"]
    K["Kafka\n(order-events topic)"]
    KEDA["KEDA ScaledObject\n(watches consumer lag)"]
    OP["order-processor workers\n(1-20 pods, based on lag)"]
    PG["PostgreSQL"]

    OA -->|"produce events"| K
    KEDA -->|"query lag"| K
    KEDA -->|"scale replicas"| OP
    OP -->|"consume events"| K
    OP -->|"write orders"| PG

    style KEDA fill:#e65100,color:#fff
    style K fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Netflix and the USL:** Netflix measured the throughput of their Zuul API gateway as a function of the number of gateway instances. They observed that throughput grew sub-linearly with instances — consistent with Amdahl's Law. By profiling, they found that ~15% of Zuul's work was serial (request logging, rate limit counter updates to Memcached). Using the USL, they predicted the maximum throughput ceiling and confirmed: adding more than 40 instances gave no additional throughput. The fix was to make the serial portions parallel (async logging, probabilistic rate limiting that avoided the shared counter).

**Brewbase KEDA during morning rush:** Brewbase's order processing workers ran at 2 pods overnight (minimal orders) and needed to handle 500+ orders/second during the 8-9am morning rush. With CPU-based HPA, the pods would scale too slowly (CPU doesn't spike until workers fall behind). With KEDA on Kafka consumer lag: at 7:55am as orders start arriving, lag builds to 500 messages → KEDA scales from 2 to 10 workers within 30 seconds → lag stabilises and clears within 2 minutes of peak arrival.

## 7. Technical demonstration

```python
# Little's Law calculation tool (not executed — reference)

def analyze_service(arrival_rate_rps: float, avg_latency_ms: float, 
                    max_concurrency: int) -> dict:
    """
    arrival_rate_rps: requests per second (λ)
    avg_latency_ms: average latency in milliseconds (W)
    max_concurrency: thread pool / connection pool size
    """
    W = avg_latency_ms / 1000  # convert to seconds
    L = arrival_rate_rps * W   # Little's Law: L = λW

    max_throughput = max_concurrency / W
    utilisation = arrival_rate_rps / max_throughput * 100

    return {
        "concurrency_needed": round(L, 1),
        "max_throughput_rps": round(max_throughput, 0),
        "utilisation_pct": round(utilisation, 1),
        "overloaded": arrival_rate_rps > max_throughput,
    }

# Brewbase scenario: 500 rps, 100ms latency, 50 threads
result = analyze_service(500, 100, 50)
# → concurrency_needed: 50.0, max_throughput_rps: 500, utilisation_pct: 100.0
# Running at 100% utilisation — any burst will cause queue growth

# After optimization: 500 rps, 60ms latency, 50 threads
result = analyze_service(500, 60, 50)
# → concurrency_needed: 30.0, max_throughput_rps: 833, utilisation_pct: 60.0
# 40% headroom for traffic spikes
```

## 8. Hands-on lab

**Lab C26-LAB17: KEDA autoscaling for Brewbase order processing**

Setup: Brewbase Kafka + order-processor deployment + KEDA installed on kind.

1. Install KEDA on kind: `kubectl apply -f https://github.com/kedacore/keda/releases/download/v2.16.0/keda-2.16.0.yaml`.
2. Create a ScaledObject for the `order-processor` deployment, with Kafka trigger, `lagThreshold: 100`, `minReplicaCount: 1`, `maxReplicaCount: 10`.
3. Send 2,000 orders to the `order-events` topic at once (simulate a burst). Observe: `kubectl get pods -n brewbase -w` shows worker pods scaling from 1 to 10. Observe `kafka-consumer-groups.sh` lag decreasing.
4. Calculate using Little's Law: at peak 1000 orders/min, 500ms per order, how many concurrent workers are needed? Verify KEDA scales to that number.
5. Set `minReplicaCount: 0`. Send no messages for 2 minutes. Observe: workers scale to zero. Send 1 message. Observe: KEDA scales from zero to 1 within `pollingInterval` seconds (cold start).
6. Measure the time from first message arriving to it being processed (cold start latency). Compare with `minReplicaCount: 1` (no cold start). Discuss: which is correct for Brewbase's morning rush use case?

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| `maxReplicaCount > partition count` for Kafka | Extra workers sit idle (Kafka assigns at most 1 consumer per partition) | Set `maxReplicaCount = partition count` |
| Low `pollingInterval` for expensive triggers | KEDA queries Kafka/RabbitMQ too frequently; adds load | Use `pollingInterval: 15–30` seconds for most triggers |
| No `cooldownPeriod` | KEDA scales up and down rapidly (thrashing) | Set `cooldownPeriod: 60–300` seconds |
| Assuming Amdahl's Law speedup is linear | Real systems have serial fractions; speedup plateaus | Measure serial fraction with profiling; use USL to model realistic capacity |
| Using HPA (CPU) for event-driven workers | Workers are idle (low CPU) even when queue depth is high | Use KEDA with queue depth or lag trigger instead of HPA for event-driven workers |

## 10. Best practices

1. **Model before scaling** — apply Little's Law with current metrics (RPS, latency, concurrency) to predict where the bottleneck is before adding instances; adding more pods to a database-bottlenecked service does not help.
2. **Use KEDA for event-driven workers, HPA for request-driven services** — KEDA responds to actual work (queue depth, lag); HPA responds to CPU/memory, which lags behind actual work for async workers.
3. **Set `maxReplicaCount = partition count` for Kafka workers** — Kafka assigns at most one consumer per partition; extra consumers are idle; always match.
4. **Allow scale-to-zero for batch workers with no overnight traffic** — batch workers that run during business hours only should scale to zero overnight to save compute cost.
5. **Measure your serial fraction** — a 20% serial fraction caps your speedup at 5×; profile to find and reduce serial work before adding more replicas.

## 11. Knowledge check

1. Little's Law `L = λW` is useful for diagnosing distributed systems because:

   a) It predicts the maximum theoretical throughput of any queuing system
   b) It relates three observable quantities — concurrency (L), throughput (λ), and latency (W) — allowing you to infer one from the other two; if latency suddenly doubles but throughput is unchanged, Little's Law predicts concurrency must have doubled too — something is holding requests in the system longer (a slow dependency, a database query, a downstream timeout); if throughput drops but latency is unchanged, concurrency must have dropped — something is throttling the number of in-flight requests; the law turns observed symptoms into concrete hypotheses about the system's behaviour
   c) It computes the exact number of servers needed for a given SLA
   d) It applies only to systems with Poisson arrival processes (exponential inter-arrival times)

2. Amdahl's Law predicts that adding more parallel workers eventually stops improving throughput because:

   a) Each worker requires coordination overhead that grows linearly with the number of workers
   b) Any workload has a portion that must be executed serially (cannot be parallelised) — examples include the leader's commit in a Raft consensus round, a database transaction log flush, or a request's dependency on a previous request's result; speedup is bounded by `1/S` where S is the serial fraction; with 10% serial work, the maximum possible speedup is 10×, regardless of how many parallel workers you add; the law motivates finding and eliminating serial bottlenecks as a prerequisite to effective horizontal scaling
   c) Parallel workers require inter-process communication that slows down each worker
   d) Modern CPUs have cache coherency protocols that limit effective parallelism to 8 cores

3. The Universal Scalability Law predicts throughput decreasing after an optimal node count because:

   a) Networks become saturated when too many nodes communicate simultaneously
   b) The USL adds a coherency cost term (κ·N(N-1)) that grows quadratically with N — in distributed systems, coherency cost represents the overhead of keeping state consistent across N nodes; as N grows, the cost of coordination (reaching consensus, synchronising caches, broadcasting state changes) grows faster than the throughput benefit of adding nodes; for Raft clusters, every write requires a quorum acknowledgement from N nodes — the round-trip cost grows with N; this is why Raft clusters are small (3 or 5 nodes): the coherency cost of a 20-node Raft cluster would dominate throughput
   c) Memory bandwidth becomes the bottleneck as more nodes share the same memory bus
   d) The scheduler overhead of managing more pods consumes available CPU

4. KEDA is preferred over Kubernetes HPA for Kafka consumer workers because:

   a) KEDA is faster to scale than HPA; it scales in seconds while HPA takes minutes
   b) CPU utilisation is a poor signal for event-driven workers: an idle Kafka consumer waiting for messages has near-zero CPU; HPA would scale down to 1 pod even if 10,000 messages are waiting in the queue; when messages arrive, CPU rises only after workers are processing; by then HPA is too slow; KEDA scales on consumer lag directly — the actual signal (pending work) rather than a derivative (CPU utilisation); this gives faster scale-out in response to work arriving and correct scale-down based on queue being empty rather than CPU being idle
   c) HPA cannot scale Kubernetes Deployments; it can only scale StatefulSets
   d) KEDA uses eBPF to intercept Kafka connections and reports lag without polling

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Apply Little's Law to Brewbase's morning rush: given arrival rate = 2,000 orders/minute at peak, average processing time = 200ms per order, and 20 worker pods (1 goroutine per pod): (a) calculate the concurrency needed; (b) calculate utilisation; (c) calculate max throughput; (d) is the system overloaded at peak? (e) how many pods are needed for 70% utilisation at peak?
2. Measure the serial fraction of Brewbase's order-processor by running it with 1, 2, 4, 8, and 16 workers on a fixed-size batch of 10,000 messages. Plot throughput vs. workers. Fit Amdahl's Law to the data to estimate S (the serial fraction). What is the predicted maximum throughput with infinite workers?
3. Research KEDA's `fallback` configuration. What happens when the KEDA metrics server is unavailable (the system KEDA queries for lag cannot be reached)? How does `fallback.failureThreshold` and `fallback.replicas` work? For Brewbase's production order-processor, what fallback replica count would you configure and why?

## 13. Lesson summary

Little's Law (L = λW) relates concurrency, throughput, and latency — an increase in latency at constant throughput implies more in-flight requests, pointing to a held resource. Amdahl's Law predicts throughput plateaus due to serial fractions in the work: `max_speedup = 1/S`. The Universal Scalability Law adds coherency cost (O(N²)) which explains throughput decreasing after adding more nodes — relevant to Raft and other consensus-based systems. KEDA autoscales Kubernetes workloads based on actual work (Kafka consumer lag, queue depth) rather than CPU — essential for event-driven workers where CPU is a lagging indicator of load.

## 14. Further learning

- [The Universal Scalability Law — Neil Gunther](http://www.perfdynamics.com/Manifesto/USLscalability.html)
- [KEDA documentation](https://keda.sh/docs/)
- [Brendan Gregg: Systems Performance — Chapter 2 (Methodology)](https://www.brendangregg.com/systems-performance-2nd-edition-book.html)
- [Applying the Universal Scalability Law to organisations](https://blog.acolyer.org/2015/04/29/applying-the-universal-scalability-law-to-organisations/)
