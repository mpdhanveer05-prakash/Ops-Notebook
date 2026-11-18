---
id: C15-L31
course: C15
module: C15-M9
title: Progressive delivery with Argo Rollouts
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L30, C15-L26, C15-L11, C11-L23]
environment: local-k8s
cost: "Free. kind on Docker Engine and public images; no accounts."
tools: ["kind v0.33.0", "kubectl", "Argo Rollouts v1.10.2", "Gateway API plugin v0.17.0", "Envoy Gateway v1.10.0", "Prometheus v3.5.0"]
diagrams: [C15-D23]
labs: [C15-LAB31]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Progressive delivery with Argo Rollouts

## 1. Lesson introduction

On Friday afternoon a Brewbase release of `orders-api` passes every test and reaches production through the normal rolling update. Twenty minutes later orders start timing out: the new version calls `inventory-api` in a way that is fine at test load and slow at real load. A Kubernetes Deployment did exactly what it promised. It replaced the old Pods with new ones, one batch at a time, as long as the new Pods were *Ready*. A readiness probe says "the process answers". It does not say "the release is good for customers". By the time someone noticed, every user was on the bad version.

**Progressive delivery** closes that gap. Instead of switching everyone at once, you expose the new version to a small share of traffic, measure it against the old one, and either continue or go back, automatically. The strategies themselves, blue-green and canary, were introduced for VMs and containers in [C11-L23](../../11_CI_CD/lessons/); this lesson does not re-teach them. It teaches how Kubernetes does it: the **Argo Rollouts** controller, which replaces the Deployment with a `Rollout`, shifts traffic in steps through the Gateway API, asks Prometheus whether the canary is healthy, and aborts by itself when it is not.

**The problem this lesson solves:** a release that is "Ready" but bad reaches all users before a human can react, and rollback depends on someone noticing.

## 2. Prerequisites

- C15-L30 and C15-L29: GitOps with Argo CD or Flux (this lesson shows how Rollouts and GitOps cooperate).
- C15-L26: a minimal Prometheus and PromQL basics (rate, ratio of counters).
- C15-L11: Gateway API: `Gateway`, `HTTPRoute`, weighted `backendRefs`.
- [C11-L23](../../11_CI_CD/lessons/): blue-green and canary concepts and when each fits.

**Self-check:**

1. What does a Deployment's rolling update use to decide a new Pod may take over? (Its readiness probe, plus `maxSurge` and `maxUnavailable` limits.)
2. In an `HTTPRoute`, what does `weight` on a `backendRef` do? (It sets the relative share of requests sent to that backend.)
3. Write a PromQL ratio for an error rate. (`sum(rate(errors[30s])) / sum(rate(total[30s]))`.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Replace a Deployment with an Argo Rollouts `Rollout` using canary and blue-green strategies.
2. Shift traffic in steps through the Gateway API using the Argo Rollouts traffic-routing plugin.
3. Gate promotion on Prometheus metrics with AnalysisTemplates and prove that a bad release aborts automatically.
4. Integrate rollouts with GitOps so that Git remains the source of truth during a canary.

## 4. Conceptual explanation

### 4.1 Why a Deployment is not enough

A Deployment offers two strategies: `Recreate` and `RollingUpdate`. Rolling update is a *replica-count* mechanism. It cannot hold a release at 10% for an hour, cannot compare the new version's metrics with the old version's, cannot send exactly 5% of *requests* to the new version (only a share of Pods, and requests spread by Service load balancing), and its only automatic stop is a Pod that never becomes Ready, or `progressDeadlineSeconds` expiring. `kubectl rollout undo` rolls back, but a human has to decide to run it.

### 4.2 Argo Rollouts at a glance

Argo Rollouts (an Argo project, current release v1.10.2 at the time of writing) adds a controller and a few custom resources:

| Resource | Purpose |
|---|---|
| `Rollout` | Replaces a Deployment. Same Pod template, selector and replicas, plus a `strategy` of `canary` or `blueGreen` |
| `AnalysisTemplate` / `ClusterAnalysisTemplate` | A reusable definition of "how to judge a release": metrics, queries, conditions |
| `AnalysisRun` | One execution of a template for one release; result `Successful`, `Failed`, `Inconclusive` or `Error` |
| `Experiment` | Runs short-lived ReplicaSets side by side for comparison (not used in the lab) |

The controller manages **ReplicaSets** itself (like a Deployment does) and labels each with `rollouts-pod-template-hash`. It also manages **two Services**, a *stable* one and a *canary* one, by changing their selectors to point at the right ReplicaSet. That label is what lets metrics be split between old and new Pods, as the lab does.

### 4.3 The Rollout resource

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: orders-api
spec:
  replicas: 4
  selector:
    matchLabels: {app: orders-api}
  template:            # exactly the Pod template you had in the Deployment
    metadata:
      labels: {app: orders-api}
    spec:
      containers: [...]
  strategy:
    canary:
      stableService: orders-api-stable
      canaryService: orders-api-canary
      steps:
        - setWeight: 10
        - pause: {duration: 30s}
        - setWeight: 30
        - pause: {}          # wait for a human: kubectl argo rollouts promote
        - setWeight: 100
```

**Converting a Deployment.** There are two ways. You can *copy the template* into a Rollout and then delete the Deployment (the lab does this; the Rollout creates its own ReplicaSet and re-points the stable Service, so the Deployment's Pods drop out of service and can be deleted without downtime). Or you can use `workloadRef`, which makes the Rollout read the Pod template from an existing Deployment and scale that Deployment down (`scaleDown: onsuccess`), useful when other tooling owns the Deployment. When you create a Rollout the **first revision goes straight to 100%**: there is nothing to compare against, so steps only apply from the second revision.

### 4.4 Canary steps

A canary strategy is a list of **steps**, executed in order whenever the Pod template changes:

- `setWeight: N` shifts N% of traffic to the new version.
- `pause: {duration: 30s}` waits; `pause: {}` waits **indefinitely** until someone promotes.
- `analysis` runs an analysis as a step and waits for its result.
- `setCanaryScale`, `experiment` and `setHeaderRoute` / `setMirrorRoute` give finer control (scale canary separately from traffic, route by header or mirror traffic).

**Replica-based versus traffic-routed weights.** Without a traffic router, `setWeight: 10` can only be approximated by Pod counts: with 4 replicas, 1 canary Pod is 25% of the Pods, and the Service spreads requests across Pods, so you cannot get 10%. With a traffic router, the controller programs the *router* (an `HTTPRoute` weight, an Istio `VirtualService`, an NGINX canary annotation) to send exactly the stated share of requests, and scales the canary ReplicaSet to match. The precise percentage and the ability to send 1% are the reason to use a router.

### 4.5 Traffic routing through the Gateway API

Argo Rollouts supports routers through plugins. The Gateway API plugin (`argoproj-labs/gatewayAPI`, v0.17.0 here) edits the `weight` fields of an `HTTPRoute` you already wrote. Three pieces are needed:

1. **Register the plugin** in the ConfigMap `argo-rollouts-config` (namespace `argo-rollouts`) with a download location, then restart the controller, which downloads the binary at start:

```yaml
data:
  trafficRouterPlugins: |-
    - name: "argoproj-labs/gatewayAPI"
      location: "https://github.com/argoproj-labs/rollouts-plugin-trafficrouter-gatewayapi/releases/download/v0.17.0/gatewayapi-plugin-linux-amd64"
```

2. **Grant RBAC** so the controller may read Services and update `httproutes` (a `ClusterRole` bound to the `argo-rollouts` ServiceAccount; the lab supplies it).
3. **Reference the route** from the Rollout and list both Services as backends in the route:

```yaml
# in the Rollout
strategy:
  canary:
    stableService: orders-api-stable
    canaryService: orders-api-canary
    trafficRouting:
      plugins:
        argoproj-labs/gatewayAPI:
          httpRoute: orders-api
          namespace: brewbase
```

```yaml
# the HTTPRoute (you own it; the controller edits the weights)
rules:
  - backendRefs:
      - {name: orders-api-stable, port: 8080, weight: 100}
      - {name: orders-api-canary, port: 8080, weight: 0}
```

During a rollout the controller writes `weight: 90/10`, then `70/30` and so on. On abort or completion it restores `100/0`. Any Gateway API implementation that honours weights works (Envoy Gateway in the lab). Remember the plugin is downloaded from the internet at controller start: air-gapped clusters must host the binary and point `location` at it.

### 4.6 Blue-green

In a blue-green Rollout the full new ReplicaSet (green) is created beside the old one (blue), and **no traffic reaches it** until you promote:

```yaml
strategy:
  blueGreen:
    activeService: orders-api-active
    previewService: orders-api-preview
    autoPromotionEnabled: false
    scaleDownDelaySeconds: 300
```

`activeService` carries production traffic; `previewService` points at green so you can test it (smoke tests, a pre-promotion analysis). Promotion swaps the active Service's selector to green in one step. The old ReplicaSet stays for `scaleDownDelaySeconds` so rollback is fast. Cost: twice the Pods during the release. Benefit: no user ever sees a mix of versions, and the switch is atomic. Canary is the better fit when you want to *learn from real traffic* gradually; blue-green when you need all-or-nothing behaviour (a breaking schema, a client that cannot mix versions) or fast reversal. Both support `prePromotionAnalysis` and `postPromotionAnalysis`.

### 4.7 Analysis: letting metrics decide

An `AnalysisTemplate` lists **metrics**. Each has a provider (Prometheus here; Datadog, New Relic, a Kubernetes Job and a plain web call also exist), a query, and conditions.

```yaml
metrics:
  - name: error-rate
    interval: 10s          # time between measurements
    initialDelay: 15s      # wait before the first one, for traffic to arrive
    count: 12              # number of measurements (omit to run until the rollout ends)
    failureLimit: 1        # tolerated failed measurements before the whole run fails
    successCondition: result[0] < 0.05
    provider:
      prometheus:
        address: http://prometheus.monitoring.svc.cluster.local:9090
        query: |
          (sum(rate(orders_http_requests_total{rollouts_pod_template_hash="{{args.canary-hash}}",code!~"2.."}[30s])) or vector(0))
          / sum(rate(orders_http_requests_total{rollouts_pod_template_hash="{{args.canary-hash}}"}[30s]))
```

`result` is the query's result vector; `result[0]` is its first sample. Conditions use a small expression language (`result[0] < 0.05`, `result[0] >= 0.99`). Three details trip people up:

- **No data is not success.** If the query returns nothing (no canary traffic yet), the measurement is an *Error*, not a pass. Use `initialDelay`, enough load, and `or vector(0)` for numerators that may legitimately have no series, as above.
- **Compare like with like.** The query filters on the canary's pod-template hash. The `args` value `valueFrom: podTemplateHashValue: Latest` supplies it at run time (`Stable` gives the old one, for a side-by-side comparison).
- **`failureLimit` versus `consecutiveErrorLimit`.** Failures (condition false) count against `failureLimit`; errors (query failed) count against `consecutiveErrorLimit` (default 4).

An analysis can be **inline** (a `- analysis:` step that blocks until done), **background** (an `analysis:` block on the strategy that runs alongside the steps from `startingStep`, as in the lab), or **pre/post-promotion** for blue-green. If an AnalysisRun fails, the Rollout **aborts**: traffic returns to the stable version, the canary is scaled down, and the Rollout reports `Degraded` with `RolloutAborted`.

### 4.8 Abort, retry, promote and the CLI

| Action | Command (kubectl plugin) | Effect |
|---|---|---|
| Watch | `kubectl argo rollouts get rollout orders-api -w` | Live tree of ReplicaSets, weights, analysis |
| Promote | `kubectl argo rollouts promote orders-api` | Skip the current pause (`--full` skips all steps) |
| Abort | `kubectl argo rollouts abort orders-api` | Return to stable now |
| Retry | `kubectl argo rollouts retry rollout orders-api` | Try the aborted release again from step 0 |
| Undo | `kubectl argo rollouts undo orders-api` | Go back to a previous revision |
| Dashboard | `kubectl argo rollouts dashboard` | Local web UI |

The plugin is optional; everything is also visible in `kubectl get rollout`, `kubectl get analysisrun` and `kubectl describe`. The lab uses plain `kubectl` so it needs no extra download.

An important consequence of abort: **the Rollout's spec still holds the bad template.** The cluster is safe because stable pods keep serving, but the desired state still says v3. Until someone changes the spec back (or fixes forward), the Rollout stays `Degraded` and aborted. That is why GitOps matters next.

### 4.9 Rollouts and GitOps together

Argo CD (or Flux) wants the cluster to equal Git; Argo Rollouts deliberately makes the cluster *temporarily different* from a naive reading of Git, because mid-canary the Services' selectors, the HTTPRoute weights and the ReplicaSets change under the GitOps tool's feet. Three rules keep them cooperating:

1. **Git holds the Rollout spec, not the live weights.** A release is a commit that changes the Pod template (image tag). Argo CD syncs that commit; the Rollouts controller then runs the steps. Nobody edits weights in Git.
2. **Ignore what the controller owns.** The Rollouts controller edits `backendRefs[].weight` on the HTTPRoute and `spec.selector` on the stable and canary Services. Without a rule, Argo CD reports `OutOfSync` mid-canary, and with `selfHeal` it would *fight* the controller. Add `ignoreDifferences`:

```yaml
spec:
  ignoreDifferences:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      jqPathExpressions:
        - .spec.rules[].backendRefs[].weight
    - kind: Service
      jsonPointers:
        - /spec/selector
  syncPolicy:
    syncOptions:
      - RespectIgnoreDifferences=true
```

3. **Health maps sensibly.** Argo CD understands the Rollout kind: a Rollout that is progressing shows `Progressing`, one that is paused (waiting for promotion) shows `Suspended`, an aborted one shows `Degraded`. A GitOps sync wave that waits for health will therefore wait for the *whole canary* to finish; keep that in mind for dependent waves.

**An abort is not a rollback in Git.** After the bad release is aborted, Git still says v3. The follow-up is a `git revert` (or a fix-forward commit). With Flux the equivalent partner is **Flagger**, a separate progressive-delivery operator in the Flux ecosystem: it watches a Deployment (it does not replace it), creates the canary and primary copies itself, drives Gateway API, Istio, Linkerd or NGINX routing, and runs metric checks. Choose Flagger when you run Flux and prefer to keep ordinary Deployments; choose Argo Rollouts when you want the Rollout resource, the CLI and dashboard, and are comfortable with the Deployment being replaced.

### 4.10 What to measure

A canary is only as good as its analysis. Start with the **golden signals** of the service, measured on the canary alone: error ratio, latency (a percentile if you have histograms, otherwise the mean as in the lab), saturation (CPU throttling, memory) and, where relevant, a business metric such as orders placed per minute. Use a **threshold**, not a comparison, for your first analysis (error ratio below 5%); a comparison against the stable version (canary error ratio no worse than stable plus a margin) is stronger but needs more data. Make sure the canary gets *enough requests*: at 10% of 10 requests per second the canary sees one request per second, and a 30-second window holds only about 30 samples. If traffic is too small, increase pause time, use header-based routing to your own load generator, or accept that this service needs a different release method.

## 5. Architecture and working principles

```mermaid
%% C15-D23 Canary steps with metric analysis and automatic rollback
%% Used in: C15-L31. Alt text: A sequence between the engineer or GitOps tool, the Rollouts controller, the Gateway HTTPRoute, Prometheus and the canary pods: the controller shifts weight in steps, an analysis run queries Prometheus, and on a failed measurement the controller aborts and restores 100 percent to the stable version.
sequenceDiagram
  participant G as Git / GitOps tool
  participant R as Rollouts controller
  participant H as HTTPRoute (Gateway)
  participant C as Canary pods
  participant P as Prometheus
  G->>R: new Pod template (v3)
  R->>C: create canary ReplicaSet
  R->>H: setWeight 10 (stable 90, canary 10)
  R->>R: start AnalysisRun (background)
  loop every 10 s
    R->>P: query error rate and latency of canary hash
    P-->>R: result
  end
  alt measurements within limits
    R->>H: setWeight 30, 60, 100
    R->>C: canary becomes stable
  else failureLimit exceeded
    R->>H: restore stable 100, canary 0
    R->>C: scale canary down
    R-->>G: Rollout Degraded: aborted
  end
```

*Figure 31.1: The controller advances a canary through weights while an AnalysisRun asks Prometheus about the canary; a failed analysis aborts and restores the stable version.*

How to read the figure:

1. A change to the Pod template (from Git, via the GitOps tool) creates a new revision. The controller creates a canary ReplicaSet.
2. It programs the `HTTPRoute` so 10% of requests go to the canary Service. The first step also scales canary Pods.
3. A background `AnalysisRun` starts at `startingStep`. Every `interval` it queries Prometheus for the canary's error rate and latency, filtered by the canary pod-template hash.
4. While measurements stay within the success conditions, steps continue (30%, 60%, 100%) and the canary ReplicaSet becomes the new stable.
5. When failures exceed `failureLimit`, the controller restores 100% to stable, scales the canary down and marks the Rollout `Degraded` (aborted). Users on the stable side never noticed.
6. Git still contains the bad template until someone reverts it.

*Alt text: A new template starts a canary; the controller raises the route weight in steps while querying Prometheus every ten seconds; good measurements promote to 100 percent, failed ones restore stable and abort.*

### 5.1 Timing and arithmetic for the lab

The lab Rollout has 4 replicas and these steps: 10%, pause 30 s, 30%, pause 30 s, 60%, pause 30 s, 100%. Analysis starts at step index 1, waits `initialDelay` 15 s, then measures every 10 s, 12 times: a full run takes 15 s plus 12 × 10 s = 135 s, longer than the three pauses (90 s), so the analysis is still measuring while the steps run. With `failureLimit: 1`, a second failed measurement fails the run. The slow release (`INVENTORY_LATENCY_MS=800`) answers 503 after 0.8 s, so both metrics fail on every measurement; with the first measurement at about 15 s and the second at 25 s the run fails roughly 25 to 30 s after the analysis starts, well before 100%. The first measurement may also return no data if the canary has not yet been scraped; that counts as an error, not a failure, so the delay and the 5-second scrape interval matter.

### 5.2 Why the canary needs its own label

If the query counted all `orders-api` Pods, the canary's 10% of requests would be diluted by the stable Pods' healthy 90%: with 100% of canary requests failing, the overall error rate would be about 10%, which a 5% threshold only just catches at the first step and would miss at smaller weights. Filtering by `rollouts_pod_template_hash` measures only the canary and makes the signal independent of the weight.

## 6. Real-world engineering examples

These are illustrative scenarios, not claims about named companies.

**Example 1: the slow dependency.** The bad release in the lab mirrors the opening story. At 10% traffic the canary's latency analysis fails within a minute; 90% of users never touch it. The incident ticket reads "release aborted by analysis at step 2" instead of "outage".

**Example 2: the metric that lied.** A team gates on error rate only. A release that returns HTTP 200 with an empty body passes every analysis. They add a business metric (orders accepted per minute, compared with stable) to the template. Lesson: analysis guards what you measure.

**Example 3: not enough traffic.** An internal admin API receives two requests per minute. A canary analysis never has data and always errors. The team uses blue-green with a `prePromotionAnalysis` that runs a smoke-test Job against the preview Service instead.

**Example 4: fighting controllers.** After enabling selfHeal for a Rollout-managed app, every canary flaps between 10% and 0% because Argo CD resets the HTTPRoute weights. Adding `ignoreDifferences` for the weights and Service selectors, with `RespectIgnoreDifferences`, ends it.

## 7. Technical demonstration

Commands are for **Linux with Docker Engine**; the lab scripts run them. Outputs show shape only.

**Step 1: observe the baseline** (a plain Deployment, v1, behind the Gateway with a load generator running).

```bash
kubectl -n brewbase get deploy,svc,httproute
kubectl -n monitoring port-forward svc/prometheus 9090:9090 &   # then open http://localhost:9090 and query orders_http_requests_total
```

**Step 2: install the plugin configuration and convert.**

```bash
kubectl apply -f files/solution/analysis.yaml
kubectl apply -f files/solution/rollout.yaml
kubectl -n brewbase get rollout orders-api -w
```

```text
NAME         DESIRED   CURRENT   UP-TO-DATE   AVAILABLE   AGE
orders-api   4         4         4            4           40s
```

The first revision goes straight to 100%. Delete the old Deployment: `kubectl -n brewbase delete deployment orders-api`.

**Step 3: release a good version (v2).**

```bash
kubectl -n brewbase patch rollout orders-api --type json \
  -p '[{"op":"replace","path":"/spec/template/spec/containers/0/env/0/value","value":"v2"}]'
kubectl -n brewbase get httproute orders-api -o jsonpath='{.spec.rules[0].backendRefs[*].weight}{"\n"}'
```

```text
90 10          (during the first step; later 70 30, 40 60, then 0 100 / 100 0 after promotion)
```

```bash
kubectl -n brewbase get analysisruns
```

```text
NAME                          STATUS       AGE
orders-api-<hash>-<rev>       Successful   2m
```

**Step 4: release a bad version (v3 with latency).**

```bash
kubectl -n brewbase patch rollout orders-api --type json -p '[
 {"op":"replace","path":"/spec/template/spec/containers/0/env/0/value","value":"v3"},
 {"op":"add","path":"/spec/template/spec/containers/0/env/-","value":{"name":"INVENTORY_LATENCY_MS","value":"800"}}]'
kubectl -n brewbase get rollout orders-api -o jsonpath='{.status.phase} {.status.message}{"\n"}'
```

```text
Degraded RolloutAborted: Rollout aborted update to revision 3: Metric "error-rate" assessed Failed ...
```

The message text varies by version. Confirm users stayed on v2: `kubectl -n brewbase exec deploy/loadgen -- curl -s http://orders-api-stable:8080/version`.

**Step 5: recover.** Restore the template (set `VERSION` back to `v2` and delete `INVENTORY_LATENCY_MS`), or run `kubectl argo rollouts undo orders-api` if you have the plugin. In a GitOps setting this is `git revert`.

## 8. Hands-on lab

**Lab C15-LAB31: Canary the orders API on real metrics** (`labs/LAB31_Canary_The_Orders_API_On_Real_Metrics/`, tier `local-k8s`, free, 60 to 90 minutes).

`setup.sh` builds a kind cluster with Envoy Gateway, Argo Rollouts and its Gateway plugin, a small Prometheus and a stand-in `orders-api` (a single-file Python mock that exposes the Brewbase metrics and honours `INVENTORY_LATENCY_MS`) behind an HTTPRoute with a load generator. You convert it to a Rollout with 10/30/60/100 steps, add an analysis on error rate and latency, release a good version and a slow one. Success: one AnalysisRun `Successful`, one `Failed`, the slow release aborted and stable still serving v2. Automation level: `full` for Ubuntu 24.04 CI (Docker needed).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `plugin ... not found` in the controller log, Rollout stuck | Plugin not registered or controller not restarted | Apply the ConfigMap in `argo-rollouts`, `kubectl -n argo-rollouts rollout restart deployment argo-rollouts`, read its logs |
| Weights never change | The controller lacks RBAC on `httproutes`, or the route name or namespace in the Rollout is wrong | Check the ClusterRoleBinding; `kubectl -n argo-rollouts logs deploy/argo-rollouts` |
| AnalysisRun `Error`, message about empty result | No data for the query: label mismatch, no traffic, scrape not yet done | Run the query in Prometheus by hand; check the relabelling and `initialDelay` |
| AnalysisRun `Inconclusive` | Conditions neither passed nor failed (for example `inconclusiveCondition` configured) | Review the template; set a clear success and failure condition |
| Rollout stuck `Paused` | A `pause: {}` step waits for a human | `kubectl argo rollouts promote` or edit the steps |
| Rollout stays `Degraded` after abort | Spec still has the bad template | Revert the template (Git revert in GitOps) or `undo` |
| Argo CD shows `OutOfSync` during canary | Controller-managed fields differ | Add `ignoreDifferences` for route weights and Service selectors |
| Canary gets almost no traffic | Weight times request rate is too small | Longer pauses, more load, or header routing for test traffic |
| Pods of the old Deployment still serve after conversion | Deployment not deleted, or Services not re-pointed yet | Wait for the Rollout to be Healthy, then delete the Deployment |

## 10. Best practices

- Gate on the **golden signals of the canary only**, with thresholds that reflect your SLO (C22), and add one business metric.
- Make the analysis a **shared template**, parameterised by arguments, so every service gets the same judgement; use `ClusterAnalysisTemplate` for platform-wide defaults.
- Use `pause: {}` (manual approval) for the last step of production rollouts until the team trusts the analysis; automate fully when it has proven itself.
- Keep steps and weights in the Rollout spec in Git; never tune weights by hand.
- Tell Argo CD to ignore controller-owned fields, and keep dependents behind health waits that expect long canaries.
- Pin the plugin version and host the binary yourself where the cluster cannot reach GitHub.
- Test the failure path on purpose, as the lab does: an analysis you have never seen fail is an analysis you cannot trust.
- Combine with PodDisruptionBudgets and sensible `maxUnavailable` so node maintenance does not mimic a bad release.

## 11. Knowledge check

1. Name two things a Deployment rolling update cannot do that a canary Rollout can.
2. In a replica-based canary with 5 replicas, what is the smallest canary share you can send, and why does a traffic router improve on it?
3. What does `pause: {}` do, and how do you continue?
4. A Rollout is created for the first time. Do the canary steps run? Explain.
5. In the lab's HTTPRoute, which fields does the Rollouts controller change, and which Services does it re-point?
6. Read this: `successCondition: result[0] < 0.05` and the query returns no samples. What status does the measurement get, and what two fixes would you make?
7. Why does the analysis query filter by `rollouts_pod_template_hash` instead of `app="orders-api"`?
8. Scenario: the analysis fails and the Rollout shows `Degraded`. Users are fine. What is still wrong, and what is the GitOps fix?
9. Argo CD keeps showing `OutOfSync` on the HTTPRoute during canaries and selfHeal resets the weights. Which setting fixes it?
10. When would you choose blue-green over canary for `orders-api`? Give two reasons.
11. Compute: 12 measurements every 10 s with a 15 s initial delay. How long does the full analysis run take, and does `failureLimit: 1` change that for a failing release?
12. Name the Flux-ecosystem alternative to Argo Rollouts and one structural difference.

Answers are in `exercises/L31_answers.md`.

## 12. Practical assignment

**Brief.** The payments team wants the same protection for `inventory-api`.

Using the lab cluster:

1. Add a second Service pair and HTTPRoute (`inventory-api`, host `inventory.brewbase.test`) for a copy of the mock named `inventory-api` (reuse the ConfigMap).
2. Write a **blue-green** Rollout for it with `autoPromotionEnabled: false`, a preview Service, and a `prePromotionAnalysis` that checks the preview's `/healthz` via a Prometheus-free provider (a `web` or `job` metric).
3. Release a new version and show it waits at the preview stage; promote it with `kubectl patch` of the Rollout status or the plugin command; show the active Service's selector moving.
4. Add a **second metric** to the orders-api AnalysisTemplate: a comparison that fails when the canary's mean latency is more than 50 ms worse than the stable's (use `podTemplateHashValue: Stable` as a second argument).
5. Write five lines on how you would put both Rollouts under Argo CD, including the exact `ignoreDifferences` entries.

**Acceptance criteria**

- The blue-green Rollout sits `Paused` after a template change with the preview Service answering the new version while the active Service still answers the old one; after promotion, active answers the new one.
- The updated AnalysisTemplate parses (`kubectl apply --dry-run=server`) and a deliberately slow canary fails it.
- The Argo CD note names the HTTPRoute weight and Service selector fields.

Hints: `exercises/L31_hints.md`. Reference solution: `exercises/L31_solution.md`.

## 13. Lesson summary

- A readiness probe proves a Pod answers; progressive delivery proves a release is good for users.
- Argo Rollouts replaces Deployments with `Rollout` resources (canary or blue-green), manages ReplicaSets and two Services, and exposes `AnalysisTemplate`/`AnalysisRun`.
- Traffic-routed canaries (Gateway API plugin) give exact request percentages; replica-based canaries only approximate them.
- Analyses query Prometheus for the canary alone; no data is an error, not success; failure aborts and restores stable automatically.
- An abort protects users but leaves the bad template in the spec: revert it in Git.
- With Argo CD, ignore controller-owned fields (HTTPRoute weights, Service selectors); Flagger is the Flux-world alternative.

## 14. Further learning

Optional, free resources:

- **Argo Rollouts documentation** (Argo Project, CNCF): https://argo-rollouts.readthedocs.io/en/stable/ . Read the canary, analysis and traffic-management sections.
- **Gateway API documentation** (Kubernetes SIG Network): https://gateway-api.sigs.k8s.io/ . The `HTTPRoute` weight semantics.
- **Argo CD documentation** (Argo Project, CNCF graduated): https://argo-cd.readthedocs.io/en/stable/ . For `ignoreDifferences` and resource health.
