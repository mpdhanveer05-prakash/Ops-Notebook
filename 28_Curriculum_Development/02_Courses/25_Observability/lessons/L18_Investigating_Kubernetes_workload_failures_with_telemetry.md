---
id: C25-L18
title: "Investigating Kubernetes workload failures with telemetry"
course: C25
module: C25-M6
lesson_number: 18
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Telemetry is only valuable during an incident if the engineer knows how to use it quickly. This lesson is a structured investigation exercise: five Brewbase failure scenarios are introduced on a Kubernetes cluster, and you use metrics, logs, and traces systematically to identify root cause and document findings. Each scenario is a realistic failure type: OOMKilled pod, slow database query, misconfigured resource limit, certificate expiry, and traffic surge.

## 2. Prerequisites

- C25-L16: Prometheus Operator
- C25-L17: Alloy DaemonSet and OTel Operator
- C25-L15: Trace backends

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Follow a structured investigation workflow: metrics → logs → traces → hypothesis → fix
2. Use `kube-state-metrics` to identify Pod status failures (OOMKilled, Pending, CrashLoopBackOff)
3. Use LogQL to find the specific log event that explains a failure
4. Use TraceQL and Tempo flame graph to pinpoint the slow span in a latency regression
5. Write an incident postmortem template from investigation findings

## 4. Conceptual explanation

### The investigation workflow

When an alert fires or a user reports a problem, follow this workflow:

```
1. SCOPE: What is the user impact? Which services are affected?
   → Grafana service overview dashboard (is it up? error rate? latency?)

2. NARROW: Which component is failing?
   → RED method: Request rate, Error rate, Duration per service
   → kube-state-metrics: Pod status, Deployment replicas

3. DETAIL: What specific event happened?
   → Logs: LogQL filter by service + level=error + time range
   → Event: Look for OOMKilled, CrashLoopBackOff, failed liveness probe

4. TRACE: Which code path is slow or failing?
   → Find a slow or error trace by time range and service
   → Flame graph: identify the critical path span

5. HYPOTHESIS: What caused this?
   → Correlate the trace/log event with the deployment annotation

6. FIX AND VERIFY: Apply the fix and confirm metrics return to baseline
   → Watch the same panels; confirm error rate drops, latency recovers
```

### Failure scenario 1: OOMKilled pod

**Symptoms:** orders-api Pod restarts; latency spikes during restart; error rate briefly spikes.

**Investigation:**
```promql
# Detection: Prometheus alert or manual check
kube_pod_container_status_waiting_reason{reason="OOMKilled"}

# Confirm: Check restart count
kube_pod_container_status_restarts_total{pod=~"orders-api.*"}

# Find: When did the OOMKill happen?
# (Last restart time — look for a sudden increase in restart count)
increase(kube_pod_container_status_restarts_total{pod=~"orders-api.*"}[5m])

# Root cause: Was memory limit too low?
kube_pod_container_resource_limits{resource="memory", container="orders-api"}
container_memory_working_set_bytes{container="orders-api"}
```

```logql
# Find the OOMKill in Kubernetes events
{job="k8s-events"} |= "OOMKilling"
```

**Fix:** Increase `resources.limits.memory` or fix the memory leak.

### Failure scenario 2: Slow database query

**Symptoms:** p99 latency spike on orders-api; error rate unchanged; error alerts not firing.

**Investigation:**
```promql
# Confirm: p99 latency spike
job:http_request_duration_seconds:p99{job="orders-api"}

# Is it database? Check PostgreSQL metrics
pg_stat_activity_count{state="active"}
rate(pg_stat_database_xact_commit[5m])
```

```logql
# Find slow requests in logs
{namespace="brewbase", app="orders-api"} | json | duration_ms > 2000
```

```traceql
# Find the slow span
{resource.service.name = "orders-api"} | duration > 2s
```

Flame graph shows: 90% of trace duration in `db.query` span with `db.statement = "SELECT * FROM orders WHERE ..."` missing an index.

**Fix:** Add database index; verify via pg_stat_user_indexes.

### Failure scenario 3: Resource limit causing CPU throttling

**Symptoms:** Intermittent high latency; CPU looks normal in node metrics; no errors.

**Investigation:**
```promql
# CPU throttling
rate(container_cpu_cfs_throttled_seconds_total{container="orders-api"}[5m])
/
rate(container_cpu_cfs_periods_total{container="orders-api"}[5m]) * 100
```

If CPU throttling ratio > 25%, the container is being CPU-throttled by the cgroup limit. Latency increases because requests queue while waiting for CPU time.

**Fix:** Increase `resources.limits.cpu` or remove CPU limits (and rely on requests only for scheduling).

### Failure scenario 4: Deployment of broken image (CrashLoopBackOff)

**Symptoms:** Orders-api stops serving requests; Deployment shows 0/3 available replicas.

**Investigation:**
```promql
# Detection
kube_deployment_status_replicas_available{deployment="orders-api"} < 1

# Confirm pods in CrashLoopBackOff
kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff", container="orders-api"}
```

```logql
# Find the startup error
{namespace="brewbase", app="orders-api"} | json | level = "fatal"
```

```bash
# In the Kubernetes cluster
kubectl describe pod <orders-api-pod> -n brewbase
kubectl logs <orders-api-pod> -n brewbase --previous
```

**Fix:** Roll back the deployment: `kubectl rollout undo deployment/orders-api -n brewbase`.

### Failure scenario 5: Traffic surge (HPA at max replicas)

**Symptoms:** Latency slowly increases; error rate rising; Deployment has max replicas.

**Investigation:**
```promql
# Is HPA at max?
kube_horizontalpodautoscaler_status_current_replicas
  == kube_horizontalpodautoscaler_spec_max_replicas

# Is traffic above normal?
sum(rate(http_requests_total{job="orders-api"}[5m]))

# Is CPU the trigger?
kube_horizontalpodautoscaler_status_current_metrics_average_utilization
```

**Fix options:** Increase HPA max replicas; optimise the slow code path found via trace; add caching.

## 5. Architecture and working principles

```mermaid
graph TD
    ALERT["Alert fires\nor user reports"]
    OVERVIEW["Grafana service\noverview dashboard\n(scope)"]
    METRICS["Prometheus\n(narrow: RED + kube-state)"]
    LOGS["Loki\n(detail: error events)"]
    TRACES["Tempo\n(trace: slow span)"]
    FIX["Fix and verify\n(watch panels return to baseline)"]

    ALERT --> OVERVIEW
    OVERVIEW -->|"which service?"| METRICS
    METRICS -->|"what event?"| LOGS
    LOGS -->|"which code path?"| TRACES
    TRACES --> FIX

    style ALERT fill:#c62828,color:#fff
    style FIX fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The incident that resolved in 8 minutes:** An alert fired: `HighErrorRate` on orders-api. The on-call engineer opened the Grafana overview dashboard. Error rate: 23%. p99 latency: 8s. CPU and memory: normal. Logs panel: `"message": "connection refused", "service": "inventory-api"`. Trace: CLIENT span to inventory-api showed `http.status_code=503`. The inventory-api `up` metric was 0 — the inventory-api Deployment had 0 available replicas (the engineer had scaled it to 0 for a manual maintenance task and forgotten to restore it). `kubectl scale deployment inventory-api --replicas=3`. Error rate returned to 0% in 2 minutes. Total MTTR: 8 minutes. Without correlated telemetry, the same investigation would have taken 45 minutes of SSH, grep, and guesswork.

**The CPU throttle that masqueraded as a code bug:** A team received user complaints about slow order processing. They spent 3 days profiling the Python code, finding no slow functions. The latency was intermittent and not reproducible locally. A team member finally checked `container_cpu_cfs_throttled_seconds_total` — CPU throttling was at 60% during business hours. The `limits.cpu` was set to `250m` for a service that needed 500m at peak. After changing the CPU limit, latency returned to normal immediately. The 3 days of profiling were wasted because no one checked infrastructure metrics first.

## 7. Technical demonstration

```bash
# Scenario setup: Inject a failure in Brewbase on Kubernetes

# Scenario 1: Set a very low memory limit on orders-api
kubectl patch deployment orders-api -n brewbase \
  --type=json \
  -p='[{"op":"replace","path":"/spec/template/spec/containers/0/resources/limits/memory","value":"50Mi"}]'
# Within minutes: OOMKilled events appear in kube-state-metrics

# Scenario 2: Inject artificial database slowness (using PSQL)
# kubectl exec -n brewbase deploy/postgres -- psql -U postgres -d brewbase \
#   -c "CREATE INDEX CONCURRENTLY ON orders(user_id);"
# (adds a lock that slows existing queries)

# Scenario 3: Check CPU throttling
kubectl exec -n brewbase deploy/orders-api -- cat /sys/fs/cgroup/cpu/cpu.stat \
  2>/dev/null | grep throttled_time || \
  kubectl exec -n brewbase deploy/orders-api -- cat /sys/fs/cgroup/cpu.stat \
  2>/dev/null | grep throttled_usec

# Investigate with PromQL
# (run from Grafana Explore or Prometheus UI)
# rate(container_cpu_cfs_throttled_seconds_total{container="orders-api"}[5m]) /
# rate(container_cpu_cfs_periods_total{container="orders-api"}[5m]) * 100

# Scenario 4: Deploy a broken image
kubectl set image deployment/orders-api orders-api=brewbase/orders-api:broken -n brewbase
# Check CrashLoopBackOff
kubectl get pods -n brewbase -l app=orders-api
# Rollback
kubectl rollout undo deployment/orders-api -n brewbase
kubectl rollout status deployment/orders-api -n brewbase
```

## 8. Hands-on lab

**Lab C25-LAB18: Investigate five Brewbase Kubernetes failures**

For each of the five failure scenarios:
1. The lab environment injects a failure (memory limit, DB slowness, CPU limit, broken image, traffic surge).
2. You investigate using only Grafana dashboards, Prometheus, Loki, and Tempo.
3. You document your investigation path: which panel you checked first, what you found at each step, and your root cause hypothesis.
4. You fix the failure and verify via telemetry that the service has recovered.
5. You write a 5-line postmortem entry (impact, root cause, resolution, contributing factors, action item).

**Success criteria for each scenario:**
- Root cause correctly identified
- Investigation path documented (not just the fix)
- Verification shown (metric returns to baseline in screenshot or PromQL output)
- One actionable improvement identified (e.g., "add OOMKilled alert", "add cpu_throttle dashboard panel")

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Starting with logs before checking metrics | Logs are expensive to scan; starting with metrics narrows the search space | Always start with the overview dashboard (RED method) to scope; then narrow to logs |
| Checking current metrics during an incident that resolved | Metrics show normal; miss the event | Always check the time range around the alert firing time, not "now" |
| Confusing "container memory usage" with "container memory limit" | Conclusion that memory is "fine" when it's near the limit | Compare `container_memory_working_set_bytes` to `kube_pod_container_resource_limits{resource="memory"}` |
| Rolling back without noting the change that caused the failure | Same failure recurs on next deploy | Always document what was different in the failing deployment before rolling back |
| CPU throttling invisible in top/htop in the container | Looks like normal CPU usage | Check `container_cpu_cfs_throttled_seconds_total` in Prometheus; `top` shows utilisation not throttle |

## 10. Best practices

1. **Investigate in the order: scope → narrow → detail → trace** — this avoids wasting time on logs before the problem is scoped; logs are the most expensive to scan manually.
2. **Keep the overview dashboard open during all investigations** — the service overview (RED method panels) gives real-time feedback as you apply fixes.
3. **Use deployment annotations as the first correlation** — a latency spike that starts exactly at a deployment annotation time is almost certainly caused by the deployment.
4. **Check CPU throttling before code profiling** — CPU throttling is invisible in application code and commonly misdiagnosed as a performance regression.
5. **Write 5-line postmortems for every significant incident** — impact, root cause, resolution, contributing factors, action item; a 5-minute postmortem prevents the same failure from taking 3 days to investigate next time.

## 11. Knowledge check

1. The correct investigation order when a user reports "orders are slow" is:

   a) Check the application code for recent changes, then run a database query plan
   b) Start with the overview dashboard to scope (which service is affected, what is the error rate and latency), then use RED method metrics to narrow to the specific service, then use logs to find the specific error event, then use traces to identify the slow code path — this order moves from broad to specific, minimising the time spent scanning irrelevant data; logs and traces are expensive to query at scale; narrowing with metrics first focuses the log and trace search on a small time window and a specific service
   c) Immediately check the most recent deployment
   d) Start with traces; they contain all information about the request

2. `container_cpu_cfs_throttled_seconds_total` measures:

   a) The total CPU time the container has used
   b) The total time the container's CPU usage was throttled by the Linux cgroup CFS (Completely Fair Scheduler) due to its `cpu.cfs_quota_us` limit — when a container reaches its CPU limit (`resources.limits.cpu`), the kernel throttles it rather than giving it more CPU; during throttled time, the container's processes are paused; this appears as increased latency (requests queue waiting for CPU) but NOT as increased CPU utilisation in `top` or in `rate(container_cpu_usage_seconds_total[5m])`; the only way to detect it is via the CFS throttle metric
   c) The number of CPU cores assigned to the container
   d) The time the container spent waiting for memory from the OS

3. When `kube_deployment_status_replicas_available == 0` and `kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"}`, the best next step is:

   a) Immediately scale up the HPA max replicas
   b) Read the container logs from the last failed Pod using `kubectl logs <pod> --previous`; the previous container log shows the stdout/stderr output from before the crash; combined with `kubectl describe pod <pod>` to see the last exit code and the reason, this usually identifies the startup error (missing environment variable, failed database connection, misconfigured port, missing file); once the root cause is identified in logs, check whether the most recent deployment changed the relevant configuration
   c) Re-deploy the same image to try again
   d) Check the node's disk space

4. CPU throttling differs from CPU saturation (high utilisation) in that:

   a) CPU throttling only occurs on bare metal; saturation only occurs on VMs
   b) CPU saturation means the CPU is busy near 100% utilisation; more work means more CPU is needed; adding more cores would help; CPU throttling means the CPU has spare capacity but the kernel artificially limits this container to a cgroup quota; the CPU may be 30% utilised overall, but the container is limited to 250m (25% of one core); when the container wants more than 250m, its processes are paused; latency increases even though the CPU is not saturated; the fix for throttling is raising the CPU limit, not adding nodes
   c) CPU saturation causes OOMKilled events; CPU throttling causes CrashLoopBackOff
   d) CPU throttling only occurs with Guaranteed QoS; saturation affects all QoS classes

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using your Kubernetes lab environment, inject all five failures (or as many as your environment supports) and document the full investigation path for each. For each scenario: (a) the first alert or symptom, (b) the first metric checked and what it showed, (c) the first log query and what it showed, (d) whether a trace was needed and what it showed, (e) the root cause in one sentence, (f) the fix, (g) the verification metric.
2. Write a Grafana dashboard panel specifically for detecting CPU throttling: a time series panel showing `container_cpu_cfs_throttled_seconds_total / container_cpu_cfs_periods_total * 100` per container, with a threshold at 25% (orange) and 50% (red). Add it to the Brewbase host/resource dashboard. Document why this panel should be on every container resource dashboard.
3. Research the Kubernetes Vertical Pod Autoscaler (VPA). How does it use historical CPU and memory metrics to recommend (or automatically apply) right-sized resource requests and limits? For the CPU throttling failure scenario, how would VPA have prevented the incident? What are the risks of using VPA in `Auto` mode versus `Recommendation` mode?

## 13. Lesson summary

The investigation workflow — scope (overview dashboard) → narrow (RED + kube-state-metrics) → detail (logs) → trace (TraceQL flame graph) — ensures efficient incident investigation without wasting time on irrelevant data. Five common Kubernetes failure patterns have distinct telemetry signatures: OOMKilled (kube-state + memory metrics + k8s events), slow DB query (trace flame graph), CPU throttling (CFS throttle metric), CrashLoopBackOff (kube-state + previous container logs), and traffic surge (HPA max replicas + RED). CPU throttling is invisible in application metrics and profiling — only visible in the CFS throttle cgroup metric. A 5-line postmortem per incident prevents repeat failures.

## 14. Further learning

- [Kubernetes troubleshooting guide](https://kubernetes.io/docs/tasks/debug/)
- [cAdvisor CPU throttling metrics](https://github.com/google/cadvisor/blob/master/docs/storage/prometheus.md)
- [Brendan Gregg — USE Method for Linux](https://www.brendangregg.com/usemethod.html)
- [Kubernetes VPA documentation](https://github.com/kubernetes/autoscaler/tree/master/vertical-pod-autoscaler)
