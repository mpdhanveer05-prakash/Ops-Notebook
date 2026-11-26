---
id: C26-L07
title: "Timeouts, retries, circuit breakers and load shedding"
course: C26
module: C26-M2
lesson_number: 7
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 170
---

## 1. Lesson introduction

A slow dependency is more dangerous than a dead one. A dead dependency fails fast — the caller gets an error immediately and can degrade gracefully. A slow dependency holds connections, threads, and goroutines while they wait for a response that may never arrive. Under load, all of a service's connection pool fills with threads waiting for the slow dependency, and the service stops responding to any requests — including ones that do not touch the slow dependency. This lesson teaches the four patterns that contain slow dependencies: timeouts, retries with backoff and jitter, circuit breakers, and load shedding.

## 2. Prerequisites

- C26-L06: API gateways, rate limiting and edge traffic

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Set timeouts from latency data and propagate deadlines across calls
2. Implement retries with exponential backoff, jitter, and a retry budget, and explain retry amplification
3. Implement a circuit breaker and bulkhead and demonstrate graceful degradation
4. Design load shedding and backpressure so overload fails fast instead of cascading
5. Diagnose a retry storm that turns a slow dependency into an outage

## 4. Conceptual explanation

### Timeouts

A timeout is not a performance optimisation — it is a resource protection mechanism. Without timeouts:
- Thread pool exhaustion: each waiting thread holds ~1MB of stack
- Connection pool exhaustion: each held connection is unavailable to other requests
- Downstream cascade: a service that holds resources for a slow dependency degrades its own callers

**Setting timeout values from latency data:**
```
p99 latency = 200ms → timeout = 500ms (2.5× p99)
p99 latency = 2s   → timeout = 5s
Never use a timeout > 10s for user-facing requests (users will retry manually)
```

**Deadline propagation:** A client sets a deadline for the entire operation. Each service in the call chain must respect the remaining deadline, not set its own independent timeout. This prevents a service from waiting 5 seconds for a response when the caller's deadline expires in 2 seconds.

```python
# Python: propagating deadlines via context (gRPC style)
import grpc
from datetime import timedelta

with grpc.insecure_channel('inventory-api:50051') as channel:
    stub = InventoryStub(channel)
    # Propagate the caller's remaining deadline
    stub.CheckStock(request, timeout=remaining_deadline_seconds)
```

For HTTP, deadlines are typically propagated via the `X-Request-Deadline-Unix` or standard timeout headers.

### Retries with exponential backoff and jitter

Retrying immediately after a failure can amplify load on a struggling service. If 1,000 clients all retry after the same 500ms delay, they all hit the service at exactly the same time — a retry thundering herd.

**Exponential backoff with full jitter:**
```python
import random
import time

def retry_with_backoff(func, max_attempts=3, base_ms=100, max_ms=10000):
    for attempt in range(max_attempts):
        try:
            return func()
        except Exception as e:
            if attempt == max_attempts - 1:
                raise
            # Full jitter: random uniform between 0 and min(cap, base * 2^attempt)
            wait_ms = random.uniform(0, min(max_ms, base_ms * (2 ** attempt)))
            time.sleep(wait_ms / 1000)
    raise Exception("Max retries exceeded")
```

**Retry budget:** Limit the fraction of a service's total requests that can be retries. If 10% of requests are retries, the service is under 1.1× load. If 100% are retries (every request is retried), the service is under 2× load.

```python
class RetryBudget:
    def __init__(self, ratio=0.1, window_seconds=10):
        self.ratio = ratio  # max 10% of requests can be retries
        self.total_requests = 0
        self.retry_requests = 0

    def can_retry(self):
        if self.total_requests == 0:
            return True
        return (self.retry_requests / self.total_requests) < self.ratio
```

**Retry amplification:** In a 3-layer call chain (A → B → C), if each layer retries 3 times, a single request can generate 3 × 3 × 3 = 27 requests to service C. Under load, C receives 27× the actual traffic — amplifying the problem rather than handling it.

**Retry safety:** Only retry idempotent operations. Never retry a payment charge without an idempotency key. GET requests are safe to retry; POST requests are only safe if idempotent.

### Circuit breaker

A circuit breaker stops sending requests to a dependency that is failing, allowing it time to recover.

**States:**
- **Closed:** normal operation; requests pass through; track failures
- **Open:** dependency is failing; reject all requests immediately (fail fast)
- **Half-open:** after `recovery_timeout`, allow one probe request; if it succeeds, close; if it fails, re-open

```python
from enum import Enum
import time

class CircuitBreakerState(Enum):
    CLOSED = "closed"
    OPEN = "open"
    HALF_OPEN = "half_open"

class CircuitBreaker:
    def __init__(self, failure_threshold=5, recovery_timeout=30):
        self.state = CircuitBreakerState.CLOSED
        self.failures = 0
        self.last_failure_time = None
        self.failure_threshold = failure_threshold
        self.recovery_timeout = recovery_timeout

    def call(self, func):
        if self.state == CircuitBreakerState.OPEN:
            if time.time() - self.last_failure_time > self.recovery_timeout:
                self.state = CircuitBreakerState.HALF_OPEN
            else:
                raise Exception("Circuit open: dependency unavailable")

        try:
            result = func()
            if self.state == CircuitBreakerState.HALF_OPEN:
                self.state = CircuitBreakerState.CLOSED
                self.failures = 0
            return result
        except Exception:
            self.failures += 1
            self.last_failure_time = time.time()
            if self.failures >= self.failure_threshold:
                self.state = CircuitBreakerState.OPEN
            raise
```

### Bulkhead

A bulkhead is an isolated thread pool or connection pool per dependency. If dependency A becomes slow and exhausts its pool, the pools for dependencies B and C remain available.

```python
from concurrent.futures import ThreadPoolExecutor

# Without bulkhead: shared thread pool
# executor = ThreadPoolExecutor(max_workers=50)

# With bulkhead: separate pools per dependency
inventory_pool = ThreadPoolExecutor(max_workers=10)  # for inventory-api calls
payment_pool = ThreadPoolExecutor(max_workers=10)    # for payment-api calls
menu_pool = ThreadPoolExecutor(max_workers=5)        # for menu-api calls

# inventory-api slowness exhausts inventory_pool but
# payment_pool and menu_pool remain available
```

### Load shedding and backpressure

**Load shedding:** When a service is overloaded, explicitly reject low-priority requests (429/503) instead of queuing them. Fast rejection allows callers to fail fast and retry less critical operations later.

**Admission control:** Queue depth or in-flight request count as a backpressure signal:
```python
MAX_IN_FLIGHT = 100

class AdmissionController:
    def __init__(self, max_in_flight):
        self.max_in_flight = max_in_flight
        self.in_flight = 0

    def __enter__(self):
        if self.in_flight >= self.max_in_flight:
            raise HTTPException(status_code=503, detail="Server overloaded")
        self.in_flight += 1
        return self

    def __exit__(self, *args):
        self.in_flight -= 1
```

**Graceful degradation:** When inventory-api is unavailable, Brewbase can:
1. Show a cached menu (acceptable degradation — menu changes infrequently)
2. Queue orders for processing when inventory recovers (acceptable if latency is tolerable)
3. Return an error only for real-time stock check (unavoidable)

## 5. Architecture and working principles

```mermaid
stateDiagram-v2
    [*] --> Closed
    Closed --> Open: failures >= threshold
    Open --> HalfOpen: recovery_timeout elapsed
    HalfOpen --> Closed: probe request succeeds
    HalfOpen --> Open: probe request fails

    state Closed {
        [*] --> PassThrough
        PassThrough --> TrackFailure: request fails
        TrackFailure --> PassThrough: failure < threshold
    }

    state Open {
        [*] --> FailFast
        FailFast: return error without calling dependency
    }
```

## 6. Real-world engineering examples

**The retry storm at Amazon:** In 2004, Amazon's Prime early checkout service experienced a cascade failure. A slow DNS resolution caused checkout to timeout. Clients retried immediately (no jitter). The DNS service, already slow, received 10× its normal load from the retry storm. This pushed it into full failure. Checkout, depending on DNS, went fully down. The cascade spread to 3 more services. Recovery took 20 minutes of manual intervention. The post-mortem produced the now-standard guidance: exponential backoff with full jitter, retry budget, and circuit breakers on all external calls.

**Netflix Hystrix (historical):** Netflix open-sourced Hystrix, their circuit breaker library, in 2012. It became the reference implementation for circuit breakers in the JVM ecosystem and is the basis for Resilience4j (its replacement). Netflix found that circuit breakers reduced their mean time to recovery (MTTR) from 20 minutes to 2 minutes for downstream dependency failures, because services failed fast instead of queuing for a slow dependency.

## 7. Technical demonstration

```python
# Measuring retry amplification factor (not executed — lab reference)

# Without circuit breaker or retry budget:
# Layer A retries 3 times
# Layer B retries 3 times
# Service C receives: 1 original × 3^2 = 9 requests per original client request

# With retry budget (each layer max 10% retries):
# Under normal load: layer A retries 10% → layer B retries 10% → C sees 1.1 × 1.1 = 1.21x load
# During a spike (100% error rate):
#   Layer A retry budget: 10% → only 10% of requests are retried → C sees 1.1x load
#   Circuit breaker opens → C sees 0 requests → recovers

# Measuring with Prometheus (after instrumentation):
# rate(http_requests_total{job="orders-api",retry="true"}[5m])
# /
# rate(http_requests_total{job="orders-api"}[5m])
# = retry fraction (should be < 0.1 under normal load)
```

## 8. Hands-on lab

**Lab C26-LAB07: The retry storm**

Setup: Brewbase with `INVENTORY_LATENCY_MS=500` (500ms artificial latency on inventory-api calls).

1. Start Brewbase with the aggressive retry configuration: `WORKER_RETRIES=5` with no backoff (immediate retry). Generate load: 50 orders/second.
2. Measure: (a) orders-api request rate before and after inventory slowness, (b) inventory-api request rate (should be >> 50 req/s), (c) p99 latency of orders-api.
3. Inject `INVENTORY_LATENCY_MS=2000`. Observe the cascade: worker threads exhaust their pool waiting for inventory-api; orders-api itself starts timing out. Record the "amplification factor": inventory-api requests / original client requests.
4. Fix step 1 — add timeouts: set `INVENTORY_TIMEOUT_MS=600` (1.2× p99 of normal inventory latency). Re-measure. How does the timeout reduce the blast radius?
5. Fix step 2 — add jittered backoff: implement `retry_with_backoff(func, max_attempts=3, base_ms=100)`. Re-measure retry amplification.
6. Fix step 3 — add circuit breaker: open after 10 failures in 30s; half-open after 30s. When inventory-api is slow, the circuit opens and orders fail fast (503 with `Retry-After: 30`). Measure: (a) how long until orders fail fast after inventory degrades, (b) recovery time after inventory returns to normal.
7. Final measurement: compare before (cascade collapse) vs. after (graceful degradation): error rate, p99 latency, inventory-api request rate.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Retry without jitter | Synchronized retry storms; burst all retries at the same time | Use full jitter: `random.uniform(0, min(cap, base * 2^attempt))` |
| Circuit breaker threshold too sensitive (opens on 1 failure) | Circuit opens on a single transient error; legitimate traffic rejected | Use sliding window: open after 50% failure rate over last 100 requests, not absolute count |
| Retry in every layer of a 5-layer call chain | 3 retries × 5 layers = 243× amplification | Set retry budget; only retry at the outermost layer; inner layers should not retry |
| Timeout longer than user's patience | Users manually retry while original request still in-flight | p99 latency × 3 is a reasonable starting timeout for user-facing calls; < 5 seconds |
| No bulkhead between dependencies | Slow dependency A exhausts the shared thread pool; dependency B fails even though it's healthy | Use separate thread pools / connection pools per dependency |

## 10. Best practices

1. **Set timeouts at 2.5–5× the dependency's p99 latency** — not at the max observed latency; use the latency distribution, not the worst case.
2. **Use full jitter for all retries** — `random.uniform(0, cap)` where cap = `min(max_wait, base * 2^attempt)`.
3. **Implement a retry budget** — no more than 10% of a service's total requests should be retries; this bounds retry amplification.
4. **Circuit breaker recovery should be tested explicitly** — a circuit that opens but never closes (because the probe request always finds the dependency still slow) causes permanent degradation; test the half-open → closed transition.
5. **Graceful degradation over hard failure** — when a dependency is unavailable, return a cached or degraded response (cached menu, queued order) rather than a hard error where the user experience permits.

## 11. Knowledge check

1. Retry amplification in a multi-layer service call is dangerous because:

   a) It increases the memory consumption of each service proportional to the retry count
   b) If each layer independently retries N times, the total requests reaching the bottom-layer service multiply exponentially — 3 retries in each of 3 layers results in up to 27 requests at the deepest layer for a single original request; under a scenario where the deepest service is slow (causing retries), the retry storm generates 27× the original load on the struggling service, making it less likely to recover; a retry budget (limiting retries to 10% of total requests) bounds this amplification factor
   c) Retries bypass authentication middleware, creating a security vulnerability
   d) Retry amplification only occurs with exponential backoff, not with fixed-delay retries

2. A circuit breaker in the OPEN state:

   a) Sends requests to the dependency and returns errors to the caller when the dependency fails
   b) Rejects all requests to the dependency immediately (fail fast) without making any network call — this protects the dependency from additional load while it recovers, frees the caller's thread immediately (instead of holding it for a timeout), and allows the caller to execute a fallback (cached response, degraded mode) quickly; the circuit remains open for `recovery_timeout` seconds, then transitions to half-open to test one probe request; if the probe succeeds, the circuit closes and normal traffic resumes
   c) Routes requests to a secondary backup dependency
   d) Logs all requests and queues them for replay when the dependency recovers

3. The correct timeout value for a service that calls an external dependency with a p99 latency of 150ms is:

   a) 150ms (equal to p99)
   b) 375–750ms (2.5–5× the p99 latency) — using p99 as the timeout would cause 1% of requests to timeout under normal conditions, generating false circuit breaker trips and misleading error metrics; 2.5–5× p99 means normal traffic is not affected by the timeout while genuinely stuck requests (due to dependency slowness) are released within a reasonable time; for user-facing requests, the absolute maximum should be 5 seconds (users abandon requests after 3–4 seconds and retry manually); for backend-to-backend calls, a tighter budget is acceptable
   c) 30 seconds (the OS TCP keepalive default)
   d) 5ms (the typical successful p50 latency)

4. Deadline propagation differs from independent per-service timeouts in that:

   a) Deadline propagation requires gRPC; independent timeouts can use any protocol
   b) With deadline propagation, the remaining time budget from the original request is passed to each downstream call — if a request has 2 seconds remaining and service A uses 1.5 seconds, service B gets only 0.5 seconds; with independent timeouts, service A has a 5-second timeout and service B also has a 5-second timeout; if both max out, the user waits 10 seconds for a request that the original caller abandoned after 2 seconds; deadline propagation prevents wasted work (processing a request whose deadline has already expired) and ensures all services respect the user's actual patience budget
   c) Deadline propagation is only needed in synchronous call chains; async messaging uses separate timeouts
   d) Independent timeouts are more accurate than deadline propagation because each service knows its own latency characteristics

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the Lab C26-LAB07 environment, implement the full resilience stack for Brewbase's inventory check: (a) timeout at 600ms, (b) retry with exponential backoff + full jitter, max 3 retries, (c) circuit breaker with 10-failure threshold and 30-second recovery, (d) bulkhead with dedicated 10-thread pool for inventory calls, (e) graceful degradation: when circuit is open, serve from cached inventory data (even if 5 minutes stale). Document the before/after comparison in a table.
2. Research the Resilience4j library for Java/JVM. How does it implement circuit breakers, bulkheads, and retry with backoff? Compare its circuit breaker's count-based vs. time-based sliding window. When would you use the count-based window vs. the time-based window?
3. Research hedged requests (also known as redundant requests or speculative execution). In what scenario are hedged requests appropriate? How does sending the same request to two replicas and using whichever responds first reduce p99 latency? What are the costs (extra load, extra processing)? For Brewbase's menu retrieval (cached, eventually consistent), is a hedged request strategy appropriate?

## 13. Lesson summary

A slow dependency is more dangerous than a failed one because it holds resources while waiting. Timeouts protect resources: set them at 2.5–5× the dependency's p99 latency. Retries must use exponential backoff with full jitter to prevent synchronized retry storms; a retry budget (max 10% of requests) bounds amplification across layers. Circuit breakers (closed → open → half-open) stop sending traffic to a failing dependency, allowing it to recover without additional load. Bulkheads (separate connection pools per dependency) prevent one slow dependency from exhausting shared resources. Load shedding (returning 503 immediately when overloaded) is preferable to queuing, which delays failure while consuming resources. Graceful degradation (cached data, queued processing) allows partial functionality during dependency unavailability.

## 14. Further learning

- [Release It! — Michael Nygard (book)](https://pragprog.com/titles/mnee2/release-it-second-edition/)
- [Exponential Backoff and Jitter — AWS Architecture Blog](https://aws.amazon.com/blogs/architecture/exponential-backoff-and-jitter/)
- [Resilience4j documentation](https://resilience4j.readme.io/docs)
- [Hystrix — Netflix Tech Blog (historical)](https://netflixtechblog.com/introducing-hystrix-for-resilience-engineering-13531c1ab362)
