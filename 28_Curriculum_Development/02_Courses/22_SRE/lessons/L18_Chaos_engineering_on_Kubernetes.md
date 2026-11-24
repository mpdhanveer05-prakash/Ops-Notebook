---
id: C22-L18
title: "Chaos engineering on Kubernetes"
course: C22
module: C22-M7
lesson_number: 18
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Chaos engineering is the practice of deliberately injecting failure into a system to verify that it can withstand real-world conditions. It is the most direct way to test reliability hypotheses: "we believe Brewbase will continue processing orders if one database replica fails" is a hypothesis — chaos engineering makes it a verified fact or a revealed gap. This lesson uses Chaos Mesh to inject pod failures, latency faults, and network partitions into Brewbase on kind.

## 2. Prerequisites

- C22-L17: Disaster recovery testing
- C15-L20: Kubernetes networking

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the chaos engineering principles and the hypothesis-first approach
2. Install and configure Chaos Mesh on a kind cluster
3. Write ChaosExperiment resources for pod failure, network latency, and kill-pod scenarios
4. Observe the impact of each experiment on Brewbase SLIs and confirm or refute the hypothesis

## 4. Conceptual explanation

### The chaos engineering principles

Netflix published the principles of chaos engineering:

1. **Build a hypothesis around steady state behaviour** — define what "normal" looks like (SLI at target, error rate < 0.1%)
2. **Vary real-world events** — inject real failure modes, not theoretical ones (pod kill, latency, partition, resource exhaustion)
3. **Run experiments in production** — confidence comes from production experiments; staging tells you what works in staging
4. **Automate experiments to run continuously** — one-time experiments are not enough; confidence requires continuous verification
5. **Minimise the blast radius** — start with the smallest possible impact (kill one pod, not all pods)

### Hypothesis-first approach

Before injecting any fault:
1. **State the hypothesis**: "If the inventory-api has 500ms of added latency, orders will still be placed successfully because the orders-api has a circuit breaker configured."
2. **Predict the outcome**: availability SLI stays above 99%, latency SLI drops slightly
3. **Define the blast radius**: 1 pod, 500ms latency, 5 minutes duration
4. **Define the abort condition**: if availability SLI drops below 95%, abort the experiment

### Chaos Mesh

Chaos Mesh is a Kubernetes-native chaos engineering platform. It provides:
- **PodChaos**: pod kill, pod failure, container kill
- **NetworkChaos**: latency, packet loss, bandwidth limit, partition
- **StressChaos**: CPU, memory stress
- **HTTPChaos**: HTTP request/response modification
- **TimeChaos**: time offset injection

Experiments are defined as Kubernetes CRDs and can be scoped to specific pods by label selector.

```yaml
# chaos-mesh-pod-kill.yaml
# Kill one orders-api pod every 5 minutes
apiVersion: chaos-mesh.org/v1alpha1
kind: PodChaos
metadata:
  name: orders-api-pod-kill
  namespace: brewbase-production
spec:
  action: pod-kill
  mode: one          # kill one pod at a time
  selector:
    namespaces:
      - brewbase-production
    labelSelectors:
      app: orders-api
  scheduler:
    cron: "@every 5m"
  duration: "30s"    # each kill lasts 30 seconds (then pod restarts)
```

```yaml
# chaos-mesh-network-latency.yaml
# Add 500ms latency to inventory-api
apiVersion: chaos-mesh.org/v1alpha1
kind: NetworkChaos
metadata:
  name: inventory-api-latency
  namespace: brewbase-production
spec:
  action: delay
  mode: one
  selector:
    namespaces:
      - brewbase-production
    labelSelectors:
      app: inventory-api
  delay:
    latency: "500ms"
    correlation: "25"
    jitter: "50ms"
  duration: "5m"
```

```yaml
# chaos-mesh-db-partition.yaml
# Simulate network partition between orders-api and PostgreSQL
apiVersion: chaos-mesh.org/v1alpha1
kind: NetworkChaos
metadata:
  name: db-partition
  namespace: brewbase-production
spec:
  action: partition
  mode: one
  selector:
    namespaces:
      - brewbase-production
    labelSelectors:
      app: orders-api
  direction: to
  target:
    selector:
      namespaces:
        - brewbase-production
      labelSelectors:
        app: postgresql
  duration: "2m"
```

### Steady state before chaos

Before injecting any fault, record the steady-state SLIs:
```
Availability SLI (5m): 0.9995 (99.95%)
Latency SLI P99 (5m):  0.9920 (99.2% under 500ms)
Async SLI (5m):        0.9980 (99.8% confirmed in 30s)
```

After the experiment, compare: did the SLIs return to steady state? How long did recovery take?

### Abort conditions

Every chaos experiment must have an abort condition — an observable threshold that stops the experiment if the blast radius exceeds acceptable limits:
- If `slo:sli_error:ratio_rate5m > 0.05` (5% error rate): abort the experiment
- If `kube_pod_container_status_restarts_total` exceeds 10 in 5 minutes: abort

Chaos Mesh supports abort via the Chaos Mesh API or by deleting the ChaosExperiment resource.

## 5. Architecture and working principles

```mermaid
graph TD
    HYPOTHESIS["Hypothesis\n(steady state + expected impact)"]
    BASELINE["Measure steady state\n(SLIs before experiment)"]
    EXPERIMENT["Chaos Mesh experiment\n(pod kill / latency / partition)"]
    OBSERVE["Observe impact\n(SLIs during experiment)"]
    ABORT["Abort condition\n(if SLI < threshold)"]
    RECOVER["Wait for recovery\n(SLIs return to steady state?)"]
    CONFIRM["Hypothesis confirmed\nor refuted"]

    HYPOTHESIS --> BASELINE --> EXPERIMENT --> OBSERVE
    OBSERVE -- "exceeds abort condition" --> ABORT
    OBSERVE --> RECOVER --> CONFIRM

    style ABORT fill:#c62828,color:#fff
    style CONFIRM fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The hypothesis that failed:** Brewbase's team believed their orders-api had a circuit breaker to inventory-api. Hypothesis: "Adding 2000ms latency to inventory-api will not degrade order placement because the circuit breaker will open after 500ms." Chaos experiment: inject 2000ms latency. Result: availability SLI dropped to 85%. Investigation: the circuit breaker had been configured but its timeout was set to 5000ms, not 500ms. The chaos experiment revealed a misconfiguration that the team believed was correct.

**The pod kill that showed the PodDisruptionBudget gap:** A platform team was confident their 3-replica orders-api could tolerate a pod kill. Hypothesis: "Killing one of three orders-api pods will not degrade availability." Chaos experiment: pod-kill mode: one. Result: availability dropped to 0% for 90 seconds (not the 5-10 seconds expected). Investigation: the PodDisruptionBudget was set to `maxUnavailable: 2`, meaning Kubernetes would allow both remaining pods to be evicted if a node was under pressure. During the experiment, the killed pod caused a cascade. Fix: PDB changed to `maxUnavailable: 1`; re-run confirmed recovery in 8 seconds.

**The chaos experiment that became a game day:** A team at a Bengaluru GCC started running chaos experiments weekly in staging. After 3 months of revealed and fixed gaps, they ran the same experiments in production during a low-traffic window, with on-call engineers and the product manager present. This became their quarterly "game day" (the subject of C22-L19). Confidence in production reliability increased measurably; the team's SLO breach rate dropped 40% in the next quarter.

## 7. Technical demonstration

```bash
# Install Chaos Mesh on kind
kubectl create namespace chaos-mesh

helm repo add chaos-mesh https://charts.chaos-mesh.org
helm repo update
helm install chaos-mesh chaos-mesh/chaos-mesh \
  --namespace chaos-mesh \
  --version 2.6.3 \
  --set chaosDaemon.runtime=containerd \
  --set chaosDaemon.socketPath=/run/containerd/containerd.sock

# Verify installation
kubectl get pods -n chaos-mesh
# Expected: chaos-controller-manager, chaos-daemon, chaos-dashboard running

# Access Chaos Mesh dashboard
kubectl port-forward svc/chaos-dashboard 2333:2333 -n chaos-mesh
# Open: http://localhost:2333

# --- Experiment 1: Pod kill ---
# Hypothesis: orders-api recovers within 15 seconds of a pod kill
# because Kubernetes will schedule a replacement pod

# Record steady state first
kubectl top pods -n brewbase-production -l app=orders-api

# Apply experiment
kubectl apply -f chaos-mesh-pod-kill.yaml

# Watch pod restarts
kubectl get pods -n brewbase-production -l app=orders-api -w

# Watch SLI in Prometheus:
# slo:sli_error:ratio_rate5m{sloth_service="brewbase-orders-api"}

# Delete experiment after 10 minutes
kubectl delete podchaos orders-api-pod-kill -n brewbase-production

# --- Experiment 2: Network latency ---
# Hypothesis: 500ms latency on inventory-api degrades latency SLI
# but availability SLI stays > 99% (circuit breaker opens at 1000ms)

kubectl apply -f chaos-mesh-network-latency.yaml

# Watch P99 latency in Prometheus:
# histogram_quantile(0.99, sum by (le) (rate(
#   http_request_duration_seconds_bucket{job="orders-api"}[5m])))

kubectl delete networkchaos inventory-api-latency -n brewbase-production
```

## 8. Hands-on lab

See [labs/LAB18_chaos_engineering/README.md](../labs/LAB18_chaos_engineering/README.md).

**Goal:** Run three chaos experiments on Brewbase: (1) pod kill for orders-api, (2) 500ms latency on inventory-api, (3) 2-minute network partition between orders-api and PostgreSQL. For each: state the hypothesis, record steady-state SLIs, inject the fault, observe the impact, and confirm or refute the hypothesis.

**Success criteria:**
- Three hypotheses documented before experiments begin
- Steady-state SLIs recorded
- Each experiment observed for 5+ minutes in Prometheus
- Hypothesis confirmed or refuted with evidence (SLI values during experiment)
- One gap identified (a hypothesis that failed) and an action item written

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Injecting fault without an abort condition | Experiment causes a production incident | Always define abort condition before the experiment; have the delete command ready |
| Running experiments without recording steady state | Cannot tell if the experiment caused degradation | Always capture baseline SLIs before starting the experiment |
| Running chaos on all pods simultaneously (`mode: all`) | Entire service becomes unavailable | Start with `mode: one`; only escalate to `mode: all` after multiple successful single-pod experiments |

## 10. Best practices

1. **Hypothesis first, chaos second** — an experiment without a hypothesis is just breaking things; the hypothesis is what determines whether the experiment succeeded.
2. **Start in staging, then move to production** — build confidence and find the obvious gaps in staging before exposing production.
3. **Define abort conditions and have the delete command ready** — chaos engineering is not about recklessness; it is about controlled experiments.
4. **Document every experiment result** — a chaos experiment that confirmed the hypothesis is as valuable as one that refuted it.
5. **Build toward continuous chaos** — a one-time experiment provides one-time confidence; continuous chaos provides ongoing verification.

## 11. Knowledge check

1. The chaos engineering principle "minimise the blast radius" means:
   a) Only run chaos experiments during maintenance windows
   b) Start with the smallest possible injection — one pod, short duration, low intensity — before escalating to larger experiments
   c) Only inject faults that do not affect production traffic
   d) Chaos experiments should only be run in staging environments

2. Before injecting a Chaos Mesh fault, the first step is:
   a) Notify all on-call engineers
   b) Record the steady-state SLIs — the baseline against which the experiment's impact will be measured
   c) Deploy a new version of the service being tested
   d) Review the previous postmortem for related faults

3. A hypothesis in chaos engineering is valuable because:
   a) It is required by the Chaos Mesh API
   b) It converts the experiment from "breaking things" to a testable claim about reliability — the result either confirms the system is resilient (as designed) or reveals a gap (design assumption was wrong)
   c) It documents the fault injection for the team's knowledge base
   d) It satisfies the Production Readiness Review checklist

4. `mode: one` in Chaos Mesh means:
   a) The experiment runs for exactly one minute
   b) The experiment targets exactly one pod (or container) at a time, minimising blast radius while still testing the fault injection
   c) The experiment applies one type of fault only
   d) The experiment runs once and does not repeat

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write three chaos engineering hypotheses for Brewbase: (a) one pod kill hypothesis for the worker service, (b) one network partition hypothesis between the worker and PostgreSQL, (c) one CPU stress hypothesis for the inventory-api. For each, include: the steady-state condition, the experiment parameters, the predicted outcome, and the abort condition.
2. Implement the abort condition as an Alertmanager rule: if the Brewbase availability SLI drops below 90% during a chaos experiment, the alert fires within 2 minutes. Write the PrometheusRule YAML and the Alertmanager receiver configuration that sends the alert to a Slack webhook (not PagerDuty — this is a low-severity automated notification).
3. Research the Simian Army (Netflix's chaos engineering toolset). What tools beyond Chaos Monkey did Netflix build (Latency Monkey, Conformity Monkey, Security Monkey, etc.)? How do they compare to Chaos Mesh's fault types? Which Simian Army tool has the closest equivalent in Chaos Mesh, and which has no equivalent?

## 13. Lesson summary

Chaos engineering converts reliability assumptions into verified facts. The hypothesis-first approach — state the steady state, predict the impact, define the blast radius and abort condition, inject the fault, observe, and confirm or refute — is what distinguishes chaos engineering from random fault injection. Chaos Mesh provides Kubernetes-native CRD-based experiments for pod failure, network degradation, CPU/memory stress, and HTTP manipulation. Start with `mode: one` and short durations; escalate gradually. Every experiment result is valuable: a confirmed hypothesis builds confidence; a refuted hypothesis reveals a gap before it becomes a production incident.

## 14. Further learning

- [Chaos Mesh documentation](https://chaos-mesh.org/docs/) — official reference
- [Principles of chaos engineering](https://principlesofchaos.org/) — the Netflix-originated principles
- [Google SRE workbook: Testing for Reliability](https://sre.google/workbook/testing-reliability/) — chaos and reliability testing
- [Chaos engineering at Netflix](https://netflixtechblog.com/chaos-engineering-upgraded-878d341f15fa) — blog post on the evolution
