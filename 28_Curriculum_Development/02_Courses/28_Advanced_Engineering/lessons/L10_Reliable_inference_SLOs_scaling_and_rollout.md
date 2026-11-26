---
id: C28-L10
title: "Reliable inference: SLOs, scaling, and rollout"
course: C28
module: C28-M4
lesson_number: 10
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Deploying a model is not the same as operating it reliably. The model server must respond within the latency that users expect, stay available through node failures, scale under load, and roll back safely when a new version degrades performance. These are operational challenges that look like classic SRE work — but with model-specific complications: cold starts take 10-60 seconds while a container for a web app starts in under a second; models are stateful (they hold weights in memory); autoscaling must account for the model load time before an instance is ready; and rolling back a model version may change business outcomes in ways that code rollbacks do not. This lesson covers the SLO framework for inference, cold start and batching trade-offs, the autoscaling options (HPA, KEDA, Knative), and diagnosing a broken InferenceService.

## 2. Prerequisites

- C28-L09: Model serving patterns and KServe

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define latency and availability SLOs appropriate for an online inference endpoint
2. Explain cold start, model-loading time, and request batching trade-offs
3. Configure autoscaling for an inference endpoint using HPA, KEDA, or Knative concurrency
4. Configure shadow deployments and A/B tests for model evaluation in production
5. Distinguish model rollback from code rollback and diagnose a broken InferenceService

## 4. Conceptual explanation

### Inference SLOs

An SLO for an inference endpoint must cover three dimensions:

| SLO dimension | Typical target | Notes |
|---|---|---|
| Latency (p99) | < 200ms (online), < 50ms (low-latency) | Measure from request receipt to response byte 1 |
| Availability | 99.9% (3 nines) or 99.5% for non-critical models | Available = returns 2xx or expected prediction, not 5xx |
| Throughput | Specific to workload (e.g. 100 req/s sustained) | Used for capacity planning, not an alert |
| Accuracy drift (optional) | PSI < 0.2 or outcome metric within 5% of baseline | Requires a separate monitoring system |

**Latency error budget:** At 99.9% availability, you have 8.7 hours of downtime per year. At 200ms p99, 0.1% of requests may exceed 200ms. Use the error budget to gate risky rollouts: if the error budget is 50% consumed, pause new releases.

```python
def compute_error_budget_status(
    slo_availability_pct: float,
    observed_availability_pct: float,
    window_days: int = 30,
) -> dict:
    """
    Compute remaining error budget for an inference endpoint.
    slo_availability_pct: target, e.g. 99.9
    observed_availability_pct: measured over the window
    """
    total_minutes = window_days * 24 * 60
    allowed_downtime_minutes = total_minutes * (1 - slo_availability_pct / 100)
    actual_downtime_minutes = total_minutes * (1 - observed_availability_pct / 100)
    remaining_minutes = allowed_downtime_minutes - actual_downtime_minutes
    consumed_pct = (actual_downtime_minutes / allowed_downtime_minutes) * 100

    return {
        "allowed_downtime_minutes": round(allowed_downtime_minutes, 1),
        "actual_downtime_minutes": round(actual_downtime_minutes, 1),
        "remaining_minutes": round(remaining_minutes, 1),
        "consumed_pct": round(consumed_pct, 1),
        "status": "healthy" if consumed_pct < 50 else "warning" if consumed_pct < 90 else "critical",
    }
```

### Cold start and model-loading time

A cold start occurs when a new model server pod is created and must load the model weights into memory before it can serve requests.

**Cold start phases:**

1. **Pod scheduling** (0-30s): Kubernetes finds a node, pulls the container image (if not cached)
2. **Storage initializer** (10-120s): KServe's init container downloads the model weights from S3/PVC
3. **Model loading** (1-60s): the model server loads weights into RAM and optionally compiles them
4. **Warmup** (optional, 1-10s): first few requests to warm CPU caches and JIT compilation

**Total cold start for a 500 MB sklearn model:** ~15-30 seconds
**Total cold start for a 7 GB LLM:** 90-300 seconds

**Cold start mitigation strategies:**

| Strategy | Description | Trade-off |
|---|---|---|
| Keep minimum 1 replica | Never scale to zero | Always-on cost |
| Pre-pull images | DaemonSet to pre-pull the model container | Disk space on every node |
| ReadinessGate | Mark pod unready until model is loaded | Requests delayed rather than failed |
| Connection draining | Drain before termination | Need graceful shutdown handler |

**KServe startup probe (prevents premature traffic):**

```yaml
# Not executed — reference
# KServe sets its own startup probe on the predictor container automatically
# but you can override the initial delay if model loading takes longer than default
spec:
  predictor:
    model:
      modelFormat:
        name: sklearn
      storageUri: "s3://brewbase-mlflow/models/demand-forecast/champion/"
      startupProbe:
        httpGet:
          path: /v2/health/ready
          port: 8080
        initialDelaySeconds: 60   # wait 60s before first probe
        periodSeconds: 10
        failureThreshold: 30      # allow up to 5 minutes of startup
      readinessProbe:
        httpGet:
          path: /v2/health/ready
          port: 8080
        initialDelaySeconds: 60
        periodSeconds: 5
        failureThreshold: 6
```

### Request batching

Batching combines multiple prediction requests into a single forward pass through the model, increasing throughput at the cost of latency.

| Metric | No batching | Batch size 8 | Batch size 32 |
|---|---|---|---|
| Throughput | 100 req/s | 400 req/s | 800 req/s |
| Latency (p99) | 20ms | 25ms | 50ms |
| CPU utilisation | 20% | 60% | 90% |
| When to use | Low volume, strict latency | Moderate volume | High volume, batch-tolerant |

**KServe/MLServer batching configuration:**

```yaml
# Not executed — reference
# MLServer (the model server KServe uses for sklearn) supports adaptive batching
# Configure via model-settings.json alongside the model binary
# {
#   "name": "demand-forecast",
#   "implementation": "mlserver_sklearn.SKLearnModel",
#   "max_batch_size": 32,
#   "max_batch_time": 0.025
# }
# This batches requests for up to 25ms or until 32 are queued, whichever comes first
```

### Autoscaling options

| Autoscaler | Scales on | Min replicas | Model cold start aware | Use case |
|---|---|---|---|---|
| HPA (CPU/memory) | CPU utilisation | 1 (can't scale to 0) | No | Traditional web services |
| KEDA | Queue depth, custom metrics, cron | 0 (scale to zero) | No (must set stabilisation window) | Event-driven, batch inference |
| Knative concurrency | In-flight requests per pod | 0 (scale to zero) | Yes (target-burst-capacity) | KServe serverless mode |

**HPA for the demand-forecast model (raw/standard mode):**

```yaml
# Not executed — reference
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: demand-forecast-predictor
  namespace: ml-serving
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: demand-forecast-predictor
  minReplicas: 1
  maxReplicas: 10
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 300    # 5-min cooldown before scale-down
      policies:
        - type: Pods
          value: 1
          periodSeconds: 60              # Remove at most 1 pod per minute
    scaleUp:
      stabilizationWindowSeconds: 60     # Scale up after 60s of sustained load
      policies:
        - type: Pods
          value: 2
          periodSeconds: 60
```

**KEDA ScaledObject for inference queue depth (online serving with request queue):**

```yaml
# Not executed — reference
apiVersion: keda.sh/v1alpha1
kind: ScaledObject
metadata:
  name: demand-forecast-scaler
  namespace: ml-serving
spec:
  scaleTargetRef:
    name: demand-forecast-predictor
  minReplicaCount: 1
  maxReplicaCount: 20
  cooldownPeriod: 300          # 5 minutes (longer than model load time)
  triggers:
    - type: prometheus
      metadata:
        serverAddress: http://prometheus.monitoring.svc.cluster.local:9090
        metricName: inference_queue_depth
        query: |
          sum(mlserver_requests_in_progress{model="demand-forecast"})
        threshold: "5"         # Scale up when >5 requests in flight per replica
```

### Shadow deployment and A/B tests

**Shadow deployment:** The new model version receives a copy of every request alongside the production model but its responses are discarded — only logged for quality comparison. Zero risk to users.

**A/B test:** A fraction of live traffic is served by the new model version and its responses are returned to users. Allows real-world feedback but exposes a subset of users to the new model's behaviour.

```python
import hashlib
import requests


PRODUCTION_URL = "http://demand-forecast.ml-serving.svc.cluster.local"
SHADOW_URL = "http://demand-forecast-shadow.ml-serving.svc.cluster.local"
AB_TEST_URL = "http://demand-forecast-v5.ml-serving.svc.cluster.local"
AB_TEST_FRACTION = 0.1   # 10% of traffic to new model


def route_inference_request(request_id: str, payload: dict) -> dict:
    """
    Route inference requests with shadow deployment and A/B test.
    """
    # Always call production
    prod_response = requests.post(
        f"{PRODUCTION_URL}/v2/models/demand-forecast/infer",
        json=payload,
        timeout=5.0,
    ).json()

    # Shadow: fire-and-forget copy (logs only, response discarded)
    try:
        shadow_response = requests.post(
            f"{SHADOW_URL}/v2/models/demand-forecast/infer",
            json=payload,
            timeout=1.0,
        ).json()
        _log_shadow_comparison(request_id, prod_response, shadow_response)
    except Exception:
        pass   # Shadow failures never affect users

    # A/B test: route 10% of requests to candidate model, return its response
    request_hash = int(hashlib.md5(request_id.encode()).hexdigest(), 16)
    if (request_hash % 100) < int(AB_TEST_FRACTION * 100):
        try:
            ab_response = requests.post(
                f"{AB_TEST_URL}/v2/models/demand-forecast/infer",
                json=payload,
                timeout=5.0,
            ).json()
            _log_ab_response(request_id, model="v5", response=ab_response)
            return ab_response
        except Exception:
            pass   # A/B failure falls back to production

    return prod_response


def _log_shadow_comparison(request_id: str, prod: dict, shadow: dict) -> None:
    prod_pred = prod["outputs"][0]["data"][0]
    shadow_pred = shadow["outputs"][0]["data"][0]
    diff_pct = abs(prod_pred - shadow_pred) / max(abs(prod_pred), 1) * 100
    # Log to metrics system for comparison analysis
    print(f"shadow_diff request={request_id} prod={prod_pred:.2f} shadow={shadow_pred:.2f} diff_pct={diff_pct:.1f}")


def _log_ab_response(request_id: str, model: str, response: dict) -> None:
    prediction = response["outputs"][0]["data"][0]
    print(f"ab_test request={request_id} model={model} prediction={prediction:.2f}")
```

### Model rollback vs code rollback

| Dimension | Code rollback | Model rollback |
|---|---|---|
| Trigger | Tests fail, errors spike | Accuracy degrades, business metric changes |
| Speed | Minutes (re-deploy) | Minutes to hours (reload model weights) |
| Detection | Automated (errors, latency) | Requires monitoring (PSI, outcome metric) |
| Side effects | Predictable (revert to known state) | May re-introduce old failure mode |
| Canary | Standard (5-30 min) | Longer needed (accuracy requires statistical power) |

**Rolling back a KServe InferenceService:**

```bash
# Rollback: update storageUri to the previous version (not executed — reference)
# kubectl patch inferenceservice demand-forecast -n ml-serving \
#   --type merge \
#   -p '{"spec": {"predictor": {"model": {"storageUri": "s3://brewbase-mlflow/models/demand-forecast/v3/"}}}}'
#
# KServe will create a new predictor deployment with the rolled-back model,
# keep the old predictor running until the new one is Ready, then switch traffic.
# This is a zero-downtime rollback.
```

### Diagnosing a broken InferenceService

```
kubectl get inferenceservice demand-forecast -n ml-serving
NAME               URL   READY   PREV   LATEST   PREVROLLEDOUTREVISION   LATESTREADYREVISION   AGE
demand-forecast          False         0                                                        8m
```

**Diagnostic ladder:**

```bash
# Step 1: Describe the InferenceService for conditions (not executed — reference)
# kubectl describe inferenceservice demand-forecast -n ml-serving
# → Look for: Ready=False, reason=RuntimeNotReady, StorageInitializerNotCompleted, etc.

# Step 2: Check the predictor pod status
# kubectl get pods -n ml-serving -l serving.kserve.io/inferenceservice=demand-forecast
# → Possible states: Init:0/1 (storage init stuck), CrashLoopBackOff (model load fail), Pending (scheduling fail)

# Step 3a: Storage init container stuck — check the init container logs
# kubectl logs -n ml-serving <pod-name> -c storage-initializer
# → Common errors:
#   "AccessDenied" → missing S3 IAM permission
#   "NoSuchKey" → wrong storageUri path
#   "connection timeout" → network policy blocking S3 egress

# Step 3b: Predictor crash — check the predictor container logs
# kubectl logs -n ml-serving <pod-name> -c kserve-container
# → Common errors:
#   "OOMKilled" → model weights exceed memory limit (increase limits.memory)
#   "Failed to load model" → model format mismatch (sklearn model with pytorch runtime)
#   "port already in use" → port conflict (check init container didn't bind 8080)

# Step 3c: Readiness never achieved — readiness probe timing
# kubectl describe pod -n ml-serving <pod-name>
# → Look for: Readiness probe failed, initialDelaySeconds too short vs model load time
#   Solution: increase initialDelaySeconds to cover model loading time
```

**Common InferenceService failure table:**

| Symptom | Root cause | Fix |
|---|---|---|
| `Init:0/1` forever | Wrong S3 URI or IAM permission | Fix storageUri or add S3 IAM policy |
| `CrashLoopBackOff`, OOMKilled | Model weights exceed memory limit | Increase `limits.memory` |
| `Running` but READY=False | Readiness probe fires before model loads | Increase `initialDelaySeconds` |
| READY=True but 503 on inference | Model server crashed after startup | Check `kserve-container` logs for inference error |
| `Pending` (never scheduled) | Insufficient resources on nodes | Add nodes or reduce resource requests |

## 5. Architecture diagram

```mermaid
sequenceDiagram
    participant CLIENT as Client
    participant ISVC as InferenceService
    participant HPA as HPA / KEDA
    participant NEW_POD as New predictor pod
    participant INIT as storage-initializer (init)
    participant PREDICTOR as kserve-container

    CLIENT->>ISVC: POST /v2/models/.../infer (burst)
    ISVC->>HPA: CPU/queue metric exceeds threshold
    HPA->>NEW_POD: Create new pod
    NEW_POD->>INIT: Run init container
    INIT->>INIT: Download model from S3 (10-60s)
    INIT->>PREDICTOR: Handoff: model on shared volume
    PREDICTOR->>PREDICTOR: Load model into RAM (1-30s)
    PREDICTOR->>ISVC: Readiness probe passes
    ISVC->>CLIENT: Route requests to new pod
```

## 6. Lab: C28-LAB10 — Diagnose a broken InferenceService

**Scenario:** You receive a PagerDuty alert: `demand-forecast InferenceService is not Ready`. Three variants of a broken InferenceService have been deployed; find the root cause of each.

```yaml
# Broken InferenceService #1: wrong storage URI (not executed — reference)
# apiVersion: serving.kserve.io/v1beta1
# kind: InferenceService
# metadata:
#   name: demand-forecast-broken-1
# spec:
#   predictor:
#     model:
#       modelFormat:
#         name: sklearn
#       storageUri: "s3://brewbase-mlflow/models/demand-forecast/non-existent-version/"
#       resources:
#         limits:
#           memory: "1Gi"

# Broken InferenceService #2: memory limit too low (not executed — reference)
# spec:
#   predictor:
#     model:
#       modelFormat:
#         name: sklearn
#       storageUri: "s3://brewbase-mlflow/models/demand-forecast/champion/"
#       resources:
#         limits:
#           memory: "64Mi"   # Too small for the model

# Broken InferenceService #3: readiness probe timeout too short (not executed — reference)
# spec:
#   predictor:
#     model:
#       modelFormat:
#         name: sklearn
#       storageUri: "s3://brewbase-mlflow/models/demand-forecast/champion/"
#       readinessProbe:
#         initialDelaySeconds: 1   # Model takes 20s to load — probe fires too soon
#         failureThreshold: 3
```

```bash
# Diagnostic commands (not executed — reference)
# for each broken InferenceService:

# kubectl describe inferenceservice demand-forecast-broken-1 -n ml-serving
# kubectl get pods -n ml-serving -l serving.kserve.io/inferenceservice=demand-forecast-broken-1
# kubectl logs -n ml-serving <pod> -c storage-initializer
# kubectl logs -n ml-serving <pod> -c kserve-container
# kubectl describe pod -n ml-serving <pod>
```

**Expected findings:**
- Broken #1: `storage-initializer` logs show `NoSuchKey` → fix storageUri
- Broken #2: pod shows `OOMKilled`, exit code 137 → increase `limits.memory` to 2Gi
- Broken #3: pod Running, `kserve-container` logs show model loaded but pod restarts → increase `initialDelaySeconds: 60`, `failureThreshold: 30`

## 7. Real-world engineering examples

**Lyft (HPA with cold start stabilisation):** Lyft's ETA model runs on KServe with an HPA configured with a 5-minute scale-down stabilisation window. Without this, HPA would scale down pods during a brief traffic lull only to need them again 2 minutes later — triggering another cold start (their model takes ~45 seconds to load). The 5-minute window means scale-down happens only after 5 minutes of sustained low load, preventing thrashing. Their scale-up is aggressive (30-second stabilisation): they'd rather pay for an extra pod than have users see slow ETAs.

**Zomato (shadow deployment for recommendation model):** Zomato uses shadow deployments when introducing new recommendation model versions. The new model runs in shadow mode for 48 hours: every recommendation request is duplicated, the shadow model's response is logged (not shown to users), and their data science team analyses whether the shadow model would have produced better recommendations (measured by click-through rate on historical data). Only after the shadow analysis shows improvement do they promote to A/B test at 5%. This two-stage approach (shadow → A/B) reduced their rollback rate from 30% to 8%.

**Netflix (error budget-driven model rollout):** Netflix's content recommendation model has a 99.9% availability SLO and a 200ms p99 latency SLO. When rolling out a new model, they block deployment if more than 50% of the monthly error budget is consumed. During a rollout, they monitor error budget burn rate: if the new version causes the burn rate to exceed 3× normal, the rollout is automatically paused and engineers are paged. This prevents a faulty model from consuming the entire month's error budget in one bad deployment.

## 8. Knowledge check

1. The main reason inference services set a longer HPA `scaleDown.stabilizationWindowSeconds` (5 minutes) compared to typical web services (60 seconds) is:

   a) Model servers have higher CPU utilisation baselines, making short stabilisation windows cause false scale-downs
   b) Model cold start times (45-120 seconds to download weights + load into memory) mean that if HPA scales down during a brief lull and must scale back up immediately, users experience 45-120 seconds of degraded capacity; a 5-minute stabilisation window prevents this thrashing by ensuring scale-down only happens after sustained low traffic, not a momentary lull; for a typical stateless web service with <1 second startup, the cost of an unnecessary scale-down is negligible and a 60-second window is fine; for model servers with long cold starts, the wrong stabilisation window directly causes SLO breaches
   c) KServe does not support scale-down stabilisation windows shorter than 5 minutes
   d) Model servers use more memory than web services, requiring longer GC pauses before the memory is reclaimed

2. The difference between shadow deployment and A/B testing for model evaluation is:

   a) Shadow deployments use the same infrastructure as production; A/B tests require a separate cluster
   b) In shadow deployment the new model's responses are logged but discarded — users only see the production model's output; in A/B testing a fraction of users receive the new model's actual responses; shadow deployment has zero user risk (if the shadow model produces wrong outputs, no one is affected) but cannot measure user-facing outcomes; A/B testing exposes a fraction of users to the new model but allows real user-outcome measurement (click-through rate, conversion, error rate); the standard pattern is shadow → A/B: validate that the model produces sensible outputs in shadow, then expose to users in A/B to measure business outcomes
   c) Shadow deployment is only used for LLMs; A/B testing is for traditional ML models
   d) A/B testing splits traffic equally (50/50); shadow deployment can use any percentage

3. A KServe InferenceService shows `READY=False`. The pod is in `Running` state. The most likely cause is:

   a) The storage initializer is still downloading the model weights — the pod cannot be Running while the init container is in progress
   b) The readiness probe is failing — the pod is Running (the main container started) but the KServe readiness probe (`GET /v2/health/ready`) is returning non-2xx; this happens when `initialDelaySeconds` is shorter than the model loading time (the probe fires while the model is still loading), or when the model server crashes after startup but the main process keeps running; to diagnose: `kubectl describe pod` to see readiness probe failure events; check `initialDelaySeconds` vs actual model load time in `kserve-container` logs; this is different from the init container phase where the pod would show `Init:0/1`, not `Running`
   c) The InferenceService CRD was not installed on the cluster — the controller cannot find the resource definition
   d) The model weights are corrupt — model loading succeeded but prediction returns NaN

4. When distinguishing model rollback from code rollback, the most significant operational difference is:

   a) Code rollbacks are always faster than model rollbacks because a container image is smaller than model weights
   b) Code rollback detection is typically automatic (error rate spike, latency increase) while model degradation detection requires monitoring model-specific metrics (prediction distribution shift, outcome metrics like conversion rate) that take hours to days to show statistical significance; this means a bad model version may run in production for 24-48 hours before the team has enough data to confirm degradation; during this time the error budget is consumed; code bugs usually manifest in minutes; this operational difference means model canaries need to run longer (days vs minutes) to collect meaningful accuracy data before full rollout; the technical rollback mechanism (patch InferenceService storageUri) is fast, but the decision to roll back is slower for models
   c) Model rollbacks require database schema migrations; code rollbacks do not
   d) KServe does not support rolling back a model — you must delete and re-create the InferenceService

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Deploy the demand-forecast InferenceService from C28-LAB09 with an HPA configured to scale between 1 and 5 replicas based on CPU utilisation (target: 70%). Use `kubectl run --image=busybox` to generate sustained load with 50 concurrent requests. Observe HPA scaling up. Then stop the load and measure how long the HPA waits before scaling down (should respect `stabilizationWindowSeconds: 300`). Report: scale-up time, scale-down time, number of replicas at peak.
2. Configure a shadow deployment: deploy a second InferenceService (`demand-forecast-shadow`) pointing to the same model. Write a Python function that sends every request to both endpoints and logs the prediction difference. Run 100 requests and report the percentage where production and shadow differ by more than 1%.
3. Intentionally break an InferenceService using each of the three failure modes in C28-LAB10. For each, record: the pod state, the error visible in the logs, and the fix applied.

## 10. Lesson summary

Inference SLOs cover latency (p99), availability, and throughput. Use error budgets to gate rollouts. Cold starts (10-120s for model weight download + loading) drive autoscaler configuration: set scale-down stabilisation windows ≥ model load time. Request batching increases throughput at the cost of latency — configure for your workload's volume and latency budget. HPA (CPU/memory) is simplest; KEDA (queue depth, custom metrics) supports scale-to-zero; Knative concurrency (serverless mode) is cold-start-aware. Shadow deployments allow zero-risk model evaluation; A/B tests collect real user-outcome data. Model rollbacks are mechanically similar to code rollbacks but detection is slower — accuracy degradation requires statistical power (hours to days). Broken InferenceService diagnostics follow the ladder: check the init container (storage issues), then the predictor container (OOM, model load), then the readiness probe (timing mismatch).

## 11. Further learning

- [KServe InferenceService reference](https://kserve.github.io/website/latest/modelserving/inference_api/)
- [MLServer adaptive batching](https://mlserver.readthedocs.io/en/latest/user-guide/adaptive-batching.html)
- [KEDA scalers for Prometheus](https://keda.sh/docs/scalers/prometheus/)
- [Google SRE book: Error budgets](https://sre.google/sre-book/error-budget/)
