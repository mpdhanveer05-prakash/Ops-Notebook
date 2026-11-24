---
id: C22-L15
title: "Load testing with k6"
course: C22
module: C22-M6
lesson_number: 15
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A service's SLO target is a commitment. Load testing is how you verify that the service can honour the commitment under realistic and peak traffic conditions — before it enters production, not during an incident. k6 is a modern, developer-friendly load testing tool that generates traffic, measures RED metrics, and exports results to Prometheus for SLO analysis. This lesson teaches how to write k6 test scenarios for Brewbase, interpret the output, and use load tests to find the breaking point.

## 2. Prerequisites

- C22-L14: Performance engineering with USE, RED and queueing

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write a k6 test script covering critical Brewbase user journeys
2. Run ramping, constant-load, and stress tests
3. Interpret k6 output to identify the service's breaking point
4. Export k6 metrics to Prometheus and correlate with SLIs

## 4. Conceptual explanation

### Load testing types

| Type | Shape | Purpose | Expected outcome |
|---|---|---|---|
| **Smoke test** | Very low load, 1–5 VUs | Verify the test script works; sanity check | No errors; baseline latency |
| **Average-load test** | Expected production traffic | Verify service meets SLO at normal load | SLI ≥ target; RED metrics baseline |
| **Stress test** | Increasing load until failure | Find the breaking point | Identify at what RPS the service degrades |
| **Spike test** | Sudden 10× traffic increase | Test behaviour under sudden load | Verify graceful degradation, not crash |
| **Soak test** | Sustained load over hours | Find memory leaks, resource exhaustion over time | Stable RED metrics over the full duration |

### k6 test anatomy

```javascript
// brewbase-load-test.js
import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend } from 'k6/metrics';

// Custom metrics
const orderErrorRate = new Rate('order_error_rate');
const orderDuration = new Trend('order_duration');

// Test configuration
export const options = {
  scenarios: {
    // Smoke test: 1 VU for 30 seconds
    smoke: {
      executor: 'constant-vus',
      vus: 1,
      duration: '30s',
      tags: { scenario: 'smoke' },
    },
    // Average load: ramp up to 50 VUs over 5 min, hold for 10 min
    average_load: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '5m', target: 50 },   // ramp up
        { duration: '10m', target: 50 },  // hold
        { duration: '2m', target: 0 },    // ramp down
      ],
      tags: { scenario: 'average_load' },
    },
  },
  // Thresholds: test fails if any are breached
  thresholds: {
    // 99.9% of requests must succeed (matches SLO)
    http_req_failed: ['rate<0.001'],
    // 99% of requests must complete within 500ms
    http_req_duration: ['p(99)<500'],
    // Custom metric
    order_error_rate: ['rate<0.001'],
  },
};

// Order placement test
function placeOrder(baseUrl) {
  const payload = JSON.stringify({
    item: 'espresso',
    quantity: 1,
    customer_id: `customer-${__VU}`,
  });

  const params = {
    headers: { 'Content-Type': 'application/json' },
    timeout: '5s',
  };

  const res = http.post(`${baseUrl}/api/orders`, payload, params);

  // Record custom metrics
  const success = res.status === 200 || res.status === 202;
  orderErrorRate.add(!success);
  orderDuration.add(res.timings.duration);

  // Built-in check
  check(res, {
    'order placement status 2xx': (r) => r.status >= 200 && r.status < 300,
    'order placement under 500ms': (r) => r.timings.duration < 500,
  });

  return success;
}

// Menu browsing test
function browseMenu(baseUrl) {
  const res = http.get(`${baseUrl}/api/menu`, { timeout: '5s' });

  check(res, {
    'menu status 200': (r) => r.status === 200,
    'menu under 300ms': (r) => r.timings.duration < 300,
  });
}

// Main test function (called once per VU per iteration)
export default function () {
  const BASE_URL = __ENV.BASE_URL || 'http://localhost:3000';

  // Simulate realistic user behaviour
  browseMenu(BASE_URL);
  sleep(1);  // 1 second think time
  placeOrder(BASE_URL);
  sleep(2);  // 2 seconds between orders
}
```

### Reading k6 output

```
✓ order placement status 2xx..........: 99.95% ✓ 5981 ✗ 3
✓ order placement under 500ms.........: 99.12% ✓ 5981 ✗ 52
✓ menu status 200.....................: 100.00% ✓ 6002 ✗ 0

http_req_duration...................: avg=142.3ms min=45.2ms med=118.5ms max=4812.3ms p(90)=287.4ms p(99)=823.1ms
http_req_failed.....................: 0.05% ✓ 3 ✗ 5981
order_error_rate....................: 0.05% ✓ 3 ✗ 5981
vus.................................: 50 min=1 max=50
```

Key metrics:
- `p(99)=823.1ms` — P99 latency is above the 500ms SLO threshold
- `http_req_failed: 0.05%` — below the 0.1% threshold (passes)
- `http_req_duration p(99)<500` threshold: FAILED (823ms > 500ms)

### Finding the breaking point

```javascript
// stress-test.js — ramping stress test to find breaking point
export const options = {
  scenarios: {
    stress: {
      executor: 'ramping-arrival-rate',
      startRate: 10,       // start at 10 req/s
      timeUnit: '1s',
      preAllocatedVUs: 100,
      stages: [
        { target: 50, duration: '5m' },   // ramp to 50 rps
        { target: 100, duration: '5m' },  // ramp to 100 rps
        { target: 150, duration: '5m' },  // ramp to 150 rps
        { target: 200, duration: '5m' },  // ramp to 200 rps
        { target: 0, duration: '2m' },    // ramp down
      ],
    },
  },
};
```

Watch the P99 latency and error rate as the load increases. The breaking point is where:
- P99 latency starts increasing non-linearly (the "knee" of the curve)
- Error rate rises above the SLO threshold (0.1% for a 99.9% SLO)

## 5. Architecture and working principles

```mermaid
graph LR
    K6["k6 test script\n(VUs + scenarios)"]
    BREWBASE["Brewbase orders-api\n(kind cluster)"]
    RESULTS["k6 output\n(HTTP metrics, checks)"]
    PROM["Prometheus\n(via k6 output: prometheus-rw)"]
    GRAFANA["Grafana\n(SLI + k6 dashboard)"]

    K6 --> BREWBASE --> RESULTS
    RESULTS --> PROM --> GRAFANA

    style K6 fill:#1565c0,color:#fff
    style GRAFANA fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The load test that prevented the launch-day outage:** Brewbase planned to launch a "happy hour" promotion: 50% discount for 30 minutes, expected 5× normal traffic. Load test at 5× traffic: orders-api broke at 2.5× (inventory-api connection exhaustion). The load test exposed the bottleneck 2 days before launch. Fix: inventory-api connection pool doubled; load test passed at 5×. Launch day: no incident.

**The soak test that caught the memory leak:** Brewbase's worker service was showing increasing memory usage in production, but no alert had fired (memory was still within limits). A 4-hour soak test at 1× load showed memory growing from 200MB to 450MB over 4 hours. Without the soak test, the memory leak would have caused an OOMKill in production on a busy weekend. Post-soak: memory leak traced to an unclosed database cursor; fixed before production impact.

**The k6 threshold that became the SLO check:** A team started using k6 thresholds (`p(99)<500`, `rate<0.001`) that exactly mirrored their SLO. Every time they deployed, the k6 load test ran in CI/CD and verified the SLO was met at expected production load. The load test replaced a week of manual testing for each release.

## 7. Technical demonstration

```bash
# Install k6 on Linux
sudo gpg -k
sudo gpg --no-default-keyring \
  --keyring /usr/share/keyrings/k6-archive-keyring.gpg \
  --keyserver hkp://keyserver.ubuntu.com:80 \
  --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] \
  https://dl.k6.io/deb stable main" | sudo tee /etc/apt/sources.list.d/k6.list
sudo apt-get update && sudo apt-get install k6

# Run smoke test
k6 run --env BASE_URL=http://localhost:3000 brewbase-load-test.js --scenario smoke

# Run average load test
k6 run --env BASE_URL=http://localhost:3000 brewbase-load-test.js --scenario average_load

# Run stress test with Prometheus output
k6 run \
  --env BASE_URL=http://localhost:3000 \
  --out=experimental-prometheus-rw \
  brew-stress-test.js

# In Grafana: watch the k6 metrics alongside Brewbase SLIs
# k6_http_req_duration_p99 (k6 metrics)
# vs.
# slo:sli_error:ratio_rate5m (SLI recording rules)
```

## 8. Hands-on lab

See [labs/LAB15_load_testing/README.md](../labs/LAB15_load_testing/README.md).

**Goal:** Write and run k6 test scenarios for Brewbase: smoke, average-load, and stress. Find the RPS at which the orders-api's P99 latency exceeds the SLO threshold. Export results to Prometheus and correlate with the SLI dashboard.

**Success criteria:**
- Smoke test passes (zero errors, latency < 200ms at 1 VU)
- Average-load test SLI checks match Prometheus-recorded SLI
- Stress test: breaking point identified (RPS where P99 > 500ms)
- Prometheus correlation: k6 `p(99)` matches `histogram_quantile(0.99, ...)` within 20%

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using `constant-vus` for arrival-rate testing | VU think time affects the actual arrival rate; difficult to reach target RPS | Use `ramping-arrival-rate` or `constant-arrival-rate` for throughput control |
| k6 results not matching Prometheus SLI | Measurement points differ (k6 measures end-to-end; Prometheus measures at the app server) | Understand and document the measurement gap; they should be directionally similar |
| Forgetting to ramp down | Abrupt k6 exit leaves in-flight requests uncounted | Always end load test scripts with a ramp-down stage |

## 10. Best practices

1. **Define thresholds before running** — k6 thresholds are pass/fail criteria; set them before the test to avoid post-hoc interpretation.
2. **Mirror SLO thresholds in k6** — `rate<0.001` (0.1% error rate) and `p(99)<500` (500ms) match a 99.9% availability and latency SLO directly.
3. **Run stress tests before every major launch** — the breaking point may change with each release.
4. **Export to Prometheus for correlation** — running k6 alongside the SLI dashboard shows whether load test impact matches the SLI.
5. **Include think time** — `sleep()` calls simulate real user behaviour; without them, k6 VUs generate unrealistically high throughput per VU.

## 11. Knowledge check

1. A stress test's primary goal is to:
   a) Verify the service has zero errors under normal load
   b) Find the breaking point — the request rate at which the service degrades (P99 latency rises non-linearly or errors exceed the SLO threshold)
   c) Confirm the service works with a single user
   d) Test the service's behaviour during a database restart

2. k6's `thresholds` configuration:
   a) Sets the maximum number of virtual users
   b) Defines pass/fail criteria for the test run — if any threshold is breached, the test exits with a non-zero status code, failing CI/CD
   c) Controls the rate of virtual user creation
   d) Limits the duration of each test scenario

3. Using `ramping-arrival-rate` instead of `ramping-vus` in a stress test:
   a) Reduces the number of virtual users required
   b) Controls the actual request rate (requests per second) independent of VU think time, making it easier to identify throughput limits
   c) Makes k6 results directly comparable to Prometheus SLI metrics
   d) Reduces load on the target system

4. A soak test running for 4 hours at 1× load is designed to find:
   a) The maximum requests per second the service can handle
   b) Memory leaks, resource exhaustion, and connection pool growth that only appear under sustained load — not visible in short tests
   c) The impact of a sudden 10× traffic spike
   d) Whether the service can handle concurrent deployments

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a complete k6 test script for Brewbase that covers three scenarios: (a) smoke test (1 VU, 30s), (b) average-load test (ramp to 50 VUs, hold 10 min), (c) stress test (ramp-arrival-rate from 10 to 200 rps). Include: thresholds that mirror the Brewbase SLO, custom metrics for order placement, and think time between requests.
2. After running the stress test, the breaking point is at 120 rps (P99 latency exceeds 500ms). Using Little's Law, calculate: (a) the expected concurrency at 120 rps with P99 of 500ms, (b) the minimum DB connection pool size to support this, (c) how the breaking point would change if the inventory-api latency increased from 50ms to 200ms.
3. Research how k6 Cloud (the hosted version of k6) differs from open-source k6 in terms of: (a) result storage and sharing, (b) distributed load generation, (c) CI/CD integration, (d) cost model. When would a team at an Indian startup use k6 Cloud vs. self-hosted open-source k6?

## 13. Lesson summary

k6 is a developer-centric load testing tool that generates traffic, measures RED metrics, and integrates with Prometheus. Test types serve different purposes: smoke tests verify correctness, average-load tests verify SLO compliance at expected traffic, stress tests find the breaking point, and soak tests find time-dependent failures. k6 thresholds mirror SLO targets, making load tests an automated SLO verification. Export metrics to Prometheus to correlate k6 results with SLI measurements. The breaking point — where P99 latency rises non-linearly and error rates exceed the SLO threshold — is the system's reliability ceiling and the basis for capacity planning.

## 14. Further learning

- [k6 documentation](https://k6.io/docs/) — official reference
- [k6 test types guide](https://k6.io/docs/test-types/) — smoke, average, stress, soak
- [k6 Prometheus output](https://k6.io/docs/results-output/real-time/prometheus-remote-write/) — integration with monitoring
