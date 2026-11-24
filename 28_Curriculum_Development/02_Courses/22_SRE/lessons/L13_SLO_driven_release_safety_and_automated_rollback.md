---
id: C22-L13
title: "SLO-driven release safety and automated rollback"
course: C22
module: C22-M5
lesson_number: 13
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

A deployment is the most common cause of production incidents. SLO-driven release safety integrates the error budget directly into the deployment process: if deploying a new version degrades the SLI beyond the allowed burn rate, the deployment is automatically paused or rolled back. This lesson covers canary deployments with Argo Rollouts, SLO-driven canary analysis using Prometheus metrics, and automated rollback when the analysis fails.

## 2. Prerequisites

- C22-L12: Production readiness reviews
- C15-L18: Helm and Kubernetes deployments
- C22-L06: Symptom-based alerting and burn-rate alerts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the canary deployment model and its SLO integration
2. Write an Argo Rollouts Rollout resource with canary steps and analysis
3. Configure an AnalysisTemplate that uses Prometheus SLI queries
4. Trigger a deployment and observe automated rollback when the canary fails

## 4. Conceptual explanation

### Why deployments cause incidents

A new version of orders-api is deployed. It introduces a regression:
- In the existing version: DB query takes 50ms
- In the new version: a missing index causes the same query to take 2000ms

With a standard Kubernetes rolling update, all pods are updated within minutes. By the time the first burn-rate alert fires, 100% of users are on the regressed version. The error budget is consumed at 10× for 20 minutes before the engineer rolls back manually.

**The goal:** detect the regression on 5% of traffic, roll back automatically before it reaches 100%.

### Canary deployment model

```
Version v1.0 (current): 100% of traffic
                        ↓
Deploy v1.1 (canary):   5% of traffic (canary)
                        95% of traffic (stable)
                        ↓
Analysis runs for 10 minutes:
  - SLI on canary pods vs. stable pods
  - If canary SLI is below threshold: FAIL → rollback to v1.0
  - If canary SLI is acceptable: PASS → promote to 25%
                        ↓
Steps: 5% → 25% → 50% → 100%
Each step: analysis + promotion gate
```

### Argo Rollouts

Argo Rollouts is a Kubernetes controller that provides advanced deployment strategies (canary, blue-green) with analysis. It replaces the standard Kubernetes Deployment for services that need progressive delivery.

Key resources:
- **Rollout**: replaces `Deployment`; defines the canary strategy and steps
- **AnalysisTemplate**: defines the query used to evaluate the canary
- **AnalysisRun**: a live evaluation (created automatically per step)

```yaml
# brewbase-orders-rollout.yaml
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: orders-api
  namespace: brewbase-production
spec:
  replicas: 10
  selector:
    matchLabels:
      app: orders-api
  template:
    metadata:
      labels:
        app: orders-api
    spec:
      containers:
        - name: orders-api
          image: brewbase/orders-api:v1.1
          ports:
            - containerPort: 3000

  strategy:
    canary:
      canaryService: orders-api-canary   # separate Service for canary pods
      stableService: orders-api-stable   # separate Service for stable pods
      trafficRouting:
        nginx:
          stableIngress: orders-api-ingress
      steps:
        - setWeight: 5          # 5% to canary
        - pause: {duration: 10m}
        - analysis:
            templates:
              - templateName: sli-analysis
            args:
              - name: service-name
                value: brewbase-orders-api
        - setWeight: 25
        - pause: {duration: 5m}
        - analysis:
            templates:
              - templateName: sli-analysis
            args:
              - name: service-name
                value: brewbase-orders-api
        - setWeight: 50
        - pause: {duration: 5m}
        - setWeight: 100
```

```yaml
# brewbase-analysis-template.yaml
apiVersion: argoproj.io/v1alpha1
kind: AnalysisTemplate
metadata:
  name: sli-analysis
  namespace: brewbase-production
spec:
  args:
    - name: service-name
  metrics:
    - name: availability-sli
      interval: 1m
      count: 10              # evaluate 10 times (over ~10 minutes)
      successCondition: "result[0] >= 0.995"   # SLI must be ≥99.5%
      failureLimit: 2        # allow 2 failures before failing the analysis
      provider:
        prometheus:
          address: http://prometheus-operated.monitoring.svc:9090
          query: |
            sum(rate(http_requests_total{
              job="{{args.service-name}}",
              handler=~"/api/orders.*",
              code=~"2.."}[5m]))
            /
            sum(rate(http_requests_total{
              job="{{args.service-name}}",
              handler=~"/api/orders.*"}[5m]))

    - name: latency-sli
      interval: 1m
      count: 10
      successCondition: "result[0] >= 0.99"   # 99% of requests under 500ms
      failureLimit: 2
      provider:
        prometheus:
          address: http://prometheus-operated.monitoring.svc:9090
          query: |
            sum(rate(http_request_duration_seconds_bucket{
              job="{{args.service-name}}",
              handler=~"/api/orders.*",
              le="0.5"}[5m]))
            /
            sum(rate(http_request_duration_seconds_count{
              job="{{args.service-name}}",
              handler=~"/api/orders.*"}[5m]))
```

### Automated rollback flow

1. `kubectl argo rollouts set image orders-api orders-api=brewbase/orders-api:v1.1 -n brewbase-production`
2. 5% of traffic routes to v1.1 pods
3. AnalysisRun evaluates availability SLI every minute for 10 minutes
4. If SLI drops below 99.5% more than twice → AnalysisRun status: Failed
5. Argo Rollouts sets rollout status: Degraded
6. Rollout automatically reverts to v1.0 (stable)
7. Alertmanager receives the rollback event and notifies the on-call engineer

## 5. Architecture and working principles

```mermaid
graph TD
    DEPLOY["kubectl argo rollouts set image"]
    CANARY5["5% canary traffic"]
    ANALYSIS["AnalysisRun\n(10 × 1-min Prometheus queries)"]
    PASS["All analyses pass\nSLI ≥ threshold"]
    FAIL["Analysis fails\nSLI < threshold"]
    PROMOTE["Promote: 5% → 25% → 50% → 100%"]
    ROLLBACK["Automated rollback\nto stable version"]
    NOTIFY["Alertmanager notification\nto on-call"]

    DEPLOY --> CANARY5 --> ANALYSIS
    ANALYSIS --> PASS --> PROMOTE
    ANALYSIS --> FAIL --> ROLLBACK --> NOTIFY

    style ROLLBACK fill:#c62828,color:#fff
    style PROMOTE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The canary that caught the N+1 query:** A team deployed a new orders-api version that introduced an N+1 query bug (one DB query per order item instead of one query for the whole order). At 5% canary, the latency SLI for the canary pods was 94% (target: 99%). The analysis failed; the rollout was automatically reverted within 15 minutes. No user ever experienced the full degradation. Without canary: the N+1 query would have degraded all 10 pods within 5 minutes of the rolling update.

**The canary that passed but shouldn't have:** A team's AnalysisTemplate used a query that counted all requests including health checks (the same mistake as in C22-L03). During the canary, the health check traffic kept the SLI at 99.9% even though order placement was failing at 20%. The canary promoted to 100%. Post-incident: AnalysisTemplate query fixed to exclude health checks.

**The 2-minute rollback:** An SRE team at an Indian fintech configured Argo Rollouts with a 5-minute analysis window. A canary deployment of the payments API failed the SLI check. The automated rollback completed 2 minutes after the analysis failed — total exposure of 5% of users for 15 minutes. Manual rollback in their previous process had taken 25 minutes (alert, acknowledge, review, execute rollback). The difference: 1.25 minutes of user impact vs. 25 minutes.

## 7. Technical demonstration

```bash
# Install Argo Rollouts in kind cluster
kubectl create namespace argo-rollouts
kubectl apply -n argo-rollouts \
  -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml

# Install kubectl argo rollouts plugin
curl -LO https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-linux-amd64
chmod +x kubectl-argo-rollouts-linux-amd64
mv kubectl-argo-rollouts-linux-amd64 /usr/local/bin/kubectl-argo-rollouts

# Apply the Rollout and AnalysisTemplate
kubectl apply -f brewbase-orders-rollout.yaml
kubectl apply -f brewbase-analysis-template.yaml

# Start a healthy canary deployment
kubectl argo rollouts set image orders-api \
  orders-api=brewbase/orders-api:v1.1 \
  -n brewbase-production

# Watch the rollout progress
kubectl argo rollouts get rollout orders-api -n brewbase-production --watch

# Start a failing canary (image with intentional regression)
kubectl argo rollouts set image orders-api \
  orders-api=brewbase/orders-api:v1.1-broken \
  -n brewbase-production

# Observe: analysis fails, rollback triggered automatically
kubectl argo rollouts get rollout orders-api -n brewbase-production --watch

# Check analysis run status
kubectl get analysisrun -n brewbase-production
kubectl describe analysisrun -n brewbase-production <analysis-run-name>

# Manual abort (if needed)
kubectl argo rollouts abort orders-api -n brewbase-production
```

## 8. Hands-on lab

See [labs/LAB13_canary_rollout/README.md](../labs/LAB13_canary_rollout/README.md).

**Goal:** Deploy Brewbase orders-api v1.1 (healthy) using Argo Rollouts canary strategy. Verify the analysis passes. Then deploy v1.1-broken (simulates a latency regression), observe the analysis fail, and confirm automated rollback to v1.0.

**Success criteria:**
- v1.1 canary promotes through all steps to 100%
- v1.1-broken canary analysis fails within 15 minutes
- Automated rollback to v1.0 confirmed (all pods on v1.0, SLI restored)
- AnalysisRun failure reason documented

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| AnalysisTemplate query includes health checks | Canary appears healthy when user traffic is failing | Exclude health check handlers from the SLI query |
| `successCondition` too strict (e.g., >= 0.9999) | Every canary fails; team stops using the tool | Align the success condition with the SLO target (usually ≥ 99.5% for a 99.9% SLO) |
| No `canaryService` / `stableService` split | Traffic splitting does not work; all traffic goes to canary | Argo Rollouts requires separate Services for canary and stable when using NGINX ingress |

## 10. Best practices

1. **Set the analysis threshold slightly below the SLO target** — the analysis threshold (99.5%) should be stricter than the SLO target (99.9%) but not so strict that every deployment fails.
2. **Use multiple metrics** — analyse both availability and latency; a regression in one may not show in the other.
3. **Allow a `failureLimit` of 1–2** — a single bad data point (network blip, Prometheus scrape delay) should not abort a good deployment.
4. **Watch the analysis dashboard during the first few deployments** — build confidence in the analysis before treating automated rollback as infallible.
5. **Test the rollback itself** — deploy a known-broken version in staging and confirm the automated rollback works before relying on it in production.

## 11. Knowledge check

1. The purpose of a canary deployment's analysis step is:
   a) To reduce the number of pods required during the deployment
   b) To evaluate the new version's SLI on a small percentage of traffic before promoting to the full fleet — catching regressions early
   c) To create a backup of the current version before the deployment starts
   d) To satisfy the Production Readiness Review's rollback testing requirement

2. If the AnalysisRun's `successCondition` is `result[0] >= 0.995` and the Prometheus query returns `0.9`, the analysis:
   a) Passes, because 0.9 is a valid floating-point number
   b) Fails (0.9 < 0.995); if `failureLimit` is 2 and this is the third failure, the rollout is aborted and rolled back
   c) Passes on the first occurrence; only fails after 10 consecutive failures
   d) Returns an error; Prometheus queries always return percentages, not decimals

3. The main advantage of automated rollback over manual rollback is:
   a) Automated rollback is faster than manual rollback; a 15-minute analysis window plus 2-minute rollback = 17 minutes of exposure for 5% of users, vs. 25+ minutes for the full fleet in a manual process
   b) Automated rollback is required by Kubernetes policy
   c) Manual rollback requires executive approval
   d) Automated rollback creates a postmortem automatically

4. When using Argo Rollouts with NGINX ingress, the separate `canaryService` and `stableService` are required because:
   a) Kubernetes does not support two Services per Deployment
   b) NGINX ingress uses Service names to route weighted traffic; without separate Services, Argo Rollouts cannot split traffic between canary and stable pods
   c) The AnalysisTemplate queries require separate Service endpoints
   d) PagerDuty requires a separate service endpoint per version

**Answers:** 1-b, 2-b, 3-a, 4-b

## 12. Practical assignment

1. Write a complete Argo Rollouts Rollout resource for Brewbase's inventory-api with a 4-step canary (5%, 25%, 50%, 100%). The analysis must check both availability (≥99.0%) and latency (≥95% under 300ms). Include the AnalysisTemplate with Prometheus queries that correctly exclude health checks.
2. The Brewbase team wants to automatically notify the on-call engineer when a canary analysis fails and an automated rollback begins. How would you configure Alertmanager to receive Argo Rollouts events and route them to PagerDuty? Sketch the architecture (Argo Rollouts → notification → Alertmanager → PagerDuty) and write the Alertmanager receiver configuration.
3. Research the difference between Argo Rollouts and Flagger as canary deployment tools for Kubernetes. Compare on: (a) how they integrate with service meshes, (b) how they define analysis metrics, (c) the rollback mechanism, (d) the ecosystem integrations (Istio, Linkerd, NGINX). Which would you choose for Brewbase on kind, and why?

## 13. Lesson summary

SLO-driven release safety integrates the error budget directly into the deployment pipeline: if a new version degrades the SLI, the deployment is paused or rolled back automatically before the full fleet is updated. Argo Rollouts implements canary deployments with Prometheus-backed analysis. The AnalysisTemplate queries must be as correct as the SLI implementation — including health check exclusion. The success condition should align with the SLO target (slightly below, to give margin). Automated rollback reduces the blast radius of deployment regressions from minutes of full-fleet exposure to minutes of canary exposure. Test the rollback itself before relying on it in production.

## 14. Further learning

- [Argo Rollouts documentation](https://argoproj.github.io/rollouts/) — the primary reference
- [Progressive delivery with Argo Rollouts](https://www.cncf.io/blog/2022/11/30/progressive-delivery-with-argo-rollouts/) — CNCF blog
- [SLO-based canary analysis](https://sre.google/workbook/canarying-releases/) — Google SRE workbook chapter
