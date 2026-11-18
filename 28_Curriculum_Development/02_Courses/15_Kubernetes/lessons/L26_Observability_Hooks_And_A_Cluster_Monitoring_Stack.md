---
id: C15-L26
course: C15
module: C15-M8
title: Observability hooks and a cluster monitoring stack
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L24, C15-L17]
environment: local-k8s
cost: "Free. kind on Docker Engine; Helm; public charts and images; no accounts."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "Helm 4 (v4.3.2)", "kube-prometheus-stack chart 93.3.1", "Bash on Ubuntu 24.04"]
diagrams: [C15-D19]
labs: [C15-LAB26]
deprecations: [DEP-21a, DEP-21b, DEP-43, DEP-07]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Observability hooks and a cluster monitoring stack

## 1. Lesson introduction

A Brewbase `worker` Pod has restarted eleven times since lunch. Nobody noticed, because nothing was watching: no dashboard, no alert, and the Pod always came back. The next time it happens during the evening rush, orders will pile up in the queue and the first person to find out will be a barista.

Kubernetes tells you a great deal about itself if you know where to look: **events** record what the control plane did, **logs** record what your containers said, **conditions** and **status** describe health, and **metrics** quantify it. This lesson starts with those built-in first-line signals and then builds a real monitoring stack: **kube-prometheus-stack**, a Helm chart that installs the Prometheus Operator, Prometheus, Alertmanager, Grafana, kube-state-metrics and node-exporter, plus the Kubernetes objects (`ServiceMonitor`, `PodMonitor`, `PrometheusRule`) that tell it what to scrape and when to alert. You will also see how to collect logs cluster-wide with a node agent.

This lesson teaches the **Kubernetes side**: installing, wiring and reading the stack. Writing good PromQL, designing alerts and tracing are the job of C25, and service level objectives belong to C22; this lesson links to them rather than repeating them.

**The problem this lesson solves:** a cluster that cannot be observed cannot be operated. You need fast signals for debugging now (events, logs, `kubectl top`) and durable signals for noticing problems before users do (metrics, alerts).

## 2. Prerequisites

- C15-L24: metrics-server, `kubectl top`, the metrics APIs; autoscaling reacts to the same signals.
- C15-L17: installing charts with Helm 4 and passing a values file.
- C15-L07: probes, resources and container states; C15-L04: Pod lifecycle.

**Self-check:**

1. What is `CrashLoopBackOff`? (A container repeatedly starting and exiting; the kubelet waits longer between restarts.)
2. What command shows the last output of a container that already restarted? (`kubectl logs POD --previous`.)
3. What does `helm install RELEASE CHART -f values.yaml` do? (Renders the chart with your values and creates the release.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Use events, container logs, kubectl top and resource conditions as first-line signals.
2. Deploy kube-prometheus-stack with Helm and scrape Brewbase metrics through ServiceMonitor and PodMonitor resources.
3. Read cluster health from kube-state-metrics and node-exporter dashboards and write one PrometheusRule alert.
4. Collect pod logs cluster-wide with a DaemonSet agent (Grafana Alloy or the OpenTelemetry Collector).

## 4. Conceptual explanation

### 4.1 First-line signals built into Kubernetes

Before any monitoring stack, four commands answer most "what is happening" questions:

```bash
kubectl get events -n brewbase --sort-by=.lastTimestamp          # what the control plane did, newest last
kubectl events -n brewbase --for pod/worker-7d9f8-abcde           # events for one object
kubectl logs -l app=worker -n brewbase --all-containers --tail=50 # logs from every Pod matching a label
kubectl logs worker-7d9f8-abcde --previous                        # the container instance that died
kubectl top pods -n brewbase                                      # live CPU and memory (needs metrics-server)
kubectl describe node NODE                                        # Conditions, Allocated resources, Events
```

Key facts:

- **Events** are objects with a short life (about an hour by default) emitted by controllers, the scheduler and the kubelet: `Scheduled`, `Pulling`, `FailedMount`, `BackOff`, `Unhealthy`. They are the first stop for "why is this Pod not running". `kubectl events` (a newer command) sorts and filters better than `kubectl get events`; `--for` selects an object.
- **Logs** are what the container wrote to stdout and stderr, stored by the container runtime on the node and removed with the Pod. `--previous` reads the last terminated instance; `-l` and `--all-containers` cover many Pods and sidecars; `-f` follows. kubectl logs is for debugging, not for retention.
- **Conditions** on nodes (`Ready`, `MemoryPressure`, `DiskPressure`, `PIDPressure`, `NetworkUnavailable`) and on Pods (`PodScheduled`, `Initialized`, `ContainersReady`, `Ready`) summarise health. `kubectl describe` prints them.
- **`kubectl top`** is live and in memory; it has no history.

These are essential but short-lived and per-object. For history, trends and alerts, you need a time-series system.

### 4.2 metrics-server and Prometheus do different jobs

| | metrics-server | Prometheus |
|---|---|---|
| Purpose | Feed `kubectl top` and autoscalers with the current CPU and memory | Store time-series metrics for dashboards, alerts and analysis |
| Data | Latest sample only, in memory | Days to months, on disk |
| Scope | Nodes and Pods CPU and memory | Anything that exposes metrics: Kubernetes components, nodes, your apps |
| Query | `kubectl top`, the resource metrics API | PromQL, HTTP API |

Run both. metrics-server is small and required by the HPA; Prometheus is the monitoring system.

### 4.3 kube-prometheus-stack

**kube-prometheus-stack** is a community Helm chart (prometheus-community) that installs a complete Kubernetes monitoring setup. Its parts:

| Component | Role |
|---|---|
| **Prometheus Operator** | A controller that watches the custom resources below and writes Prometheus and Alertmanager configuration for you |
| **Prometheus** | Scrapes targets, stores time series, evaluates alert rules |
| **Alertmanager** | Receives alerts from Prometheus, groups, silences and routes them (to chat, email, paging) |
| **Grafana** | Dashboards; the chart ships many for Kubernetes |
| **kube-state-metrics (KSM)** | Turns Kubernetes **object state** into metrics: `kube_pod_container_status_restarts_total`, `kube_deployment_status_replicas_available`, `kube_node_status_condition` |
| **node-exporter** | A DaemonSet exposing **node** (host) metrics: CPU, memory, disk, network |

Install with a trimmed values file, because the defaults target a full-size cluster:

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm install kps prometheus-community/kube-prometheus-stack --version 93.3.1 \
  --namespace monitoring --create-namespace -f values.yaml
```

Pin the chart version: this chart changes quickly and has had breaking changes between major versions, so always read the upgrade notes in its README before bumping. In `values.yaml` for a laptop you typically shorten retention, drop resource requests, disable the scrapers that cannot reach kind's control-plane components (`kubeEtcd`, `kubeScheduler`, `kubeControllerManager`, `kubeProxy`) and let Prometheus select monitors from **all** namespaces and labels, not only those labelled by this release (`serviceMonitorSelectorNilUsesHelmValues: false`). That last setting is the most common reason a new ServiceMonitor is ignored.

### 4.4 The monitoring custom resources

The operator replaces hand-written Prometheus configuration with Kubernetes objects:

- **`ServiceMonitor`**: "scrape the Pods behind Services that match these labels, on this named port, at this path". It selects **Services** and then their endpoints.
- **`PodMonitor`**: the same, selecting **Pods** directly; for Pods with no Service (workers, DaemonSets).
- **`PrometheusRule`**: alerting and recording rules in PromQL, grouped.
- **`Probe`**, **`AlertmanagerConfig`**, **`ScrapeConfig`**: blackbox probes, routing config and generic scrape targets.

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: orders-api
  namespace: brewbase
spec:
  selector:
    matchLabels: {app: orders-api}      # labels on the Service
  endpoints:
    - port: http                         # the NAME of a Service port, not the number
      path: /metrics
      interval: 15s
```

Label-selection pitfalls account for most "my target is missing" problems: the ServiceMonitor's `selector` must match **labels on the Service** (not on the Pods); `port` is the Service port **name**; the ServiceMonitor must be in a namespace Prometheus is allowed to watch (`namespaceSelector` and Prometheus' own selectors); Prometheus must select the ServiceMonitor by its labels (the `release` label rule in default chart values, or the `...NilUsesHelmValues: false` setting above); and the Service must have endpoints (Ready Pods). The Prometheus UI **Status → Targets** page and **Status → Service Discovery** show what was found and why a target is down.

### 4.5 A PrometheusRule alert

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: brewbase-worker
  namespace: brewbase
spec:
  groups:
    - name: brewbase.workers
      rules:
        - alert: WorkerCrashLooping
          expr: increase(kube_pod_container_status_restarts_total{namespace="brewbase", pod=~"worker.*"}[5m]) >= 3
          for: 1m
          labels: {severity: page}
          annotations:
            summary: "Worker {{ $labels.pod }} restarted {{ $value | printf \"%.0f\" }} times in 5 minutes"
```

`expr` is a PromQL expression: when it returns any series, the alert is **pending**; after it has stayed true for `for`, it is **firing** and sent to Alertmanager. `increase(counter[5m])` is the growth of a counter over 5 minutes. Write rules around **symptoms and readiness** rather than every metric; alert design (what to page on, severity, runbooks) is taught in C25-L06 and the query language in C25-L16.

Useful cluster-level signals from kube-state-metrics and node-exporter: container restarts (`kube_pod_container_status_restarts_total`), Pods not ready or Pending (`kube_pod_status_phase`), Deployment shortfall (`kube_deployment_spec_replicas` minus `kube_deployment_status_replicas_available`), node pressure conditions (`kube_node_status_condition{condition="MemoryPressure",status="true"}`), node CPU and disk from node-exporter, and Pods near their memory limit.

### 4.6 What changed: Prometheus 3.x and old examples

Prometheus 3.0 (released November 2024) removed or changed several things that break copy-pasted examples (DEP-43):

- **Regular expression `.`** now matches newlines too, which can change the result of patterns that assumed it did not.
- **Range selectors are left-open**: a sample exactly at the start of a range is no longer included, which can change results of `rate()` and `increase()` slightly on small windows.
- **Histogram bucket label `le`** values and some text-format handling changed (`le="1.0"` is now normalised), so queries matching literal label strings may need updates.
- **Alertmanager v1 API support was removed**: only the v2 API remains, so old Alertmanager or integration settings must use v2.
- **Scrape protocol and content-type handling is stricter**: a target that returns a missing or invalid `Content-Type` fails to scrape unless you set a fallback protocol.
- Several **command-line flags and feature flags** were removed or renamed.

kube-prometheus-stack versions recent enough for this course run Prometheus 3. When an older tutorial's query or configuration fails, check the Prometheus 3.0 migration guide first.

### 4.7 Collecting logs cluster-wide

`kubectl logs` reads from the node and loses data when Pods are deleted. A **log agent** runs on every node (a **DaemonSet**, C15-L08), reads container log files from `/var/log/pods`, adds Kubernetes labels (namespace, Pod, container) and ships them to a log store such as Loki. Two current choices:

- **Grafana Alloy**, Grafana's distribution of the OpenTelemetry Collector, which replaces the retired **Grafana Agent** (end of life; repository archived) and **Promtail** (end of life) (DEP-21a, DEP-21b). It uses a configuration language of components that you wire together: discover Pods, tail files, relabel, send to Loki.
- **OpenTelemetry Collector** (vendor-neutral): a `filelog` receiver reads container logs, processors add attributes, and exporters send to Loki, Elasticsearch or an OTLP backend.

Either runs as a DaemonSet with a read-only host mount of `/var/log/pods`, a ServiceAccount allowed to list Pods (for labels), and modest resource requests. Log pipelines, retention and cost are C25 topics; here you only need to understand the deployment shape and why it is a DaemonSet.

### 4.8 Live views: Headlamp and k9s

Dashboards are for trends; for live inspection use a terminal UI or a lightweight web UI. **k9s** is a terminal UI that lists Pods, shows logs, describes objects and execs into containers with a few keystrokes. **Headlamp** (a Kubernetes SIG UI project) is the maintained web dashboard. The old **Kubernetes Dashboard** project was archived in January 2026, so do not follow tutorials that install it (DEP-07). Neither tool replaces metrics and alerts.

### 4.9 Where the depth lives

This lesson ends where C25 begins. PromQL (rates, aggregation, histograms), alert design (symptom versus cause, severity, runbooks, avoiding alert fatigue) and tracing belong to C25 (C25-L06 and C25-L16 are the entry points). Service level objectives and error budgets belong to C22. Keep your Kubernetes-level rules small: restarts, replicas, node pressure, saturation.

## 5. Architecture and working principles

### 5.1 The monitoring stack and the scrape flow

```mermaid
%% C15-D19 Monitoring stack on Kubernetes - operator CRDs and scrape flow
%% Used in: C15-L26. Alt text: An architecture diagram of kube-prometheus-stack. The user applies ServiceMonitor, PodMonitor and PrometheusRule resources. The Prometheus Operator watches them and writes configuration for Prometheus and Alertmanager. Prometheus scrapes the Brewbase pods, kube-state-metrics and node-exporter, evaluates rules and sends firing alerts to Alertmanager. Grafana queries Prometheus to draw dashboards.
flowchart LR
    U["You: kubectl apply or Helm"] --> CR["ServiceMonitor, PodMonitor, PrometheusRule"]
    CR --> OP["Prometheus Operator"]
    OP -->|"generates scrape and rule config"| P["Prometheus"]
    OP -->|"generates routing config"| AM["Alertmanager"]
    subgraph TGT["Scrape targets"]
        APP["Brewbase pods /metrics"]
        KSM["kube-state-metrics: object state"]
        NE["node-exporter (DaemonSet): host metrics"]
        KL["kubelet and cAdvisor: container metrics"]
    end
    P -->|"HTTP scrape every 15 to 30 s"| APP
    P --> KSM
    P --> NE
    P --> KL
    P -->|"firing alerts"| AM
    AM -->|"notifications"| N["Chat, email, paging"]
    G["Grafana"] -->|"PromQL"| P
```

*Figure 1. Operator custom resources drive Prometheus configuration; Prometheus scrapes targets and sends alerts to Alertmanager; Grafana reads from Prometheus.*

How to read it:

1. You declare what to monitor with `ServiceMonitor`, `PodMonitor` and `PrometheusRule` objects (usually shipped with the application's chart).
2. The Prometheus Operator watches those objects and writes the Prometheus and Alertmanager configuration and reloads them.
3. Prometheus discovers targets through the Kubernetes API and scrapes each one over HTTP; targets are the application Pods, kube-state-metrics, node-exporter and the kubelet's cAdvisor endpoint.
4. Prometheus evaluates alert rules on the stored series; firing alerts go to Alertmanager, which groups and routes notifications.
5. Grafana runs PromQL queries against Prometheus to draw dashboards.

**Alt text:** a left-to-right architecture from custom resources through the operator to Prometheus, its scrape targets, Alertmanager and Grafana.

### 5.2 What each metric source tells you

- **Application metrics** (`/metrics` on each Brewbase service): request rate, errors, latency, queue depth. Each Brewbase service exposes `/metrics` in Prometheus format (Reference Application).
- **kubelet and cAdvisor**: per-container CPU, memory, filesystem and network (`container_cpu_usage_seconds_total`, `container_memory_working_set_bytes`).
- **kube-state-metrics**: desired and observed state of objects, not usage. Restarts, replicas, Pod phases, node conditions, PVC status. It answers "is Kubernetes in the state I asked for".
- **node-exporter**: the host: CPU, memory, disk space and I/O, network, load. It answers "is the machine healthy".

A single question often needs two sources: "why is `orders-api` slow" might combine its latency histogram, its CPU throttling (cAdvisor) and node memory pressure (node-exporter).

### 5.3 Pull model and scrape lifecycle

Prometheus **pulls**: every `interval` it requests `/metrics` from each target and stores the samples with the labels attached by service discovery (namespace, Pod, job). A target that fails to scrape is marked `down` (the synthetic metric `up == 0`), which is itself an alert signal. Because discovery is automatic, new Pods are scraped as soon as they match a monitor. Metrics from short-lived Jobs need a push gateway or a different approach; rules for them are a C25 topic.

## 6. Real-world engineering examples

1. **The silent restarter.** A service restarts every few hours because of a memory leak. Without monitoring nobody knows; with `increase(kube_pod_container_status_restarts_total[1h]) > 3` as a warning alert, the team sees the leak a week before it causes an outage.
2. **A ServiceMonitor that matches nothing.** A developer adds a ServiceMonitor but the target never appears. The cause is a label mismatch: the selector matches labels on the Pods, not the Service. Fixing the selector, then checking Status → Targets, resolves it in minutes.
3. **Node disk fills.** node-exporter shows `/var/lib/containerd` at 92 percent on one node; image garbage collection is failing. The alert fires before the kubelet starts evicting Pods for `DiskPressure`.
4. **Alert fatigue.** A team alerts on every Pod restart and on CPU over 70 percent. Pages arrive nightly and are ignored. Rewriting alerts to focus on customer-visible symptoms and crash loops (C25) restores trust.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

Linux (Ubuntu 24.04) with a kind cluster and Helm 4. Output is typical.

### 7.1 Install and look

```bash
cat > values.yaml <<'EOF'
fullnameOverride: kps
grafana:
  adminPassword: lab-only-not-a-secret
prometheus:
  prometheusSpec:
    retention: 6h
    serviceMonitorSelectorNilUsesHelmValues: false
    podMonitorSelectorNilUsesHelmValues: false
    ruleSelectorNilUsesHelmValues: false
kubeEtcd: {enabled: false}
kubeScheduler: {enabled: false}
kubeControllerManager: {enabled: false}
kubeProxy: {enabled: false}
EOF
helm install kps prometheus-community/kube-prometheus-stack --version 93.3.1 -n monitoring --create-namespace -f values.yaml --wait --timeout 10m
kubectl -n monitoring get pods
```

```text
NAME                                  READY   STATUS    RESTARTS   AGE
alertmanager-kps-alertmanager-0       2/2     Running   0          2m
kps-grafana-6d8b9c7f5-xk2lq           3/3     Running   0          2m
kps-kube-state-metrics-5c9d8-abcde    1/1     Running   0          2m
kps-operator-7f6b5d9c4-zxcvb          1/1     Running   0          2m
kps-prometheus-node-exporter-qwert    1/1     Running   0          2m
prometheus-kps-prometheus-0           2/2     Running   0          2m
```

Pod names and counts vary with the chart version. Reach Prometheus with a port-forward: `kubectl -n monitoring port-forward svc/kps-prometheus 9090` and open `http://localhost:9090/targets`.

### 7.2 Query without a UI

```bash
kubectl get --raw "/api/v1/namespaces/monitoring/services/kps-prometheus:http-web/proxy/api/v1/query?query=up" | head -c 300
```

The API server proxies the request to Prometheus, which needs no port-forward. `up == 1` means a target scraped successfully.

### 7.3 Wire an application with a ServiceMonitor

For a Service labelled `app: orders-api` with a port named `http`, apply the ServiceMonitor from section 4.4. Within about 30 seconds `orders-api` appears under Status → Targets. If it does not, work through the five pitfalls in section 4.4 in order: Service labels, port name, namespace, Prometheus selector, Endpoints.

### 7.4 Trigger and see an alert

A Deployment whose container exits at once restarts repeatedly. With the rule from section 4.5 (adjusted to the Pod name), Prometheus shows the alert as `pending` and then `firing`; Alertmanager lists it: `kubectl get --raw "/api/v1/namespaces/monitoring/services/kps-alertmanager:http-web/proxy/api/v2/alerts"`. The lab does exactly this with the Brewbase `WORKER_CRASH_RATE` failure switch.

### 7.5 A log agent in one look

A log agent is a DaemonSet with a read-only host mount; a minimal OpenTelemetry Collector `filelog` receiver reads `/var/log/pods/*/*/*.log`. The structure to recognise is: DaemonSet, `hostPath: /var/log/pods` (read-only), a ServiceAccount with permission to list Pods, and an exporter endpoint. See the stretch goal in the lab.

## 8. Hands-on lab

**Lab C15-LAB26, Monitor Brewbase and the cluster** (tier `local-k8s`, free, about 120 minutes). Folder: `labs/LAB26_Monitor_Brewbase_And_The_Cluster/`.

You install kube-prometheus-stack with a trimmed values file on a kind cluster, deploy stand-in Brewbase services that expose `/metrics`, add ServiceMonitors for the two APIs and a PodMonitor for the worker, build a small Grafana dashboard (request rate, restarts, queue depth), add a `PrometheusRule` for crash-looping Pods, and then enable the Brewbase failure switch `WORKER_CRASH_RATE` on the worker. Success: the alert fires in Alertmanager within five minutes. `solution.sh` does all of it and `check.sh` verifies targets, the rule and the firing alert. The stand-in services serve a static metrics file, so values are not real traffic; the wiring is the point. (SIM-K8S does not cover this lesson.)

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| ServiceMonitor created, target missing | Selector matches Pod labels instead of Service labels; port name wrong; Prometheus not selecting it | Compare `kubectl get svc --show-labels`; use `port` name; set `serviceMonitorSelectorNilUsesHelmValues: false` |
| Target `DOWN` with `context deadline exceeded` | Network policy or wrong port or path | Test from a Pod with `curl`; check NetworkPolicies (C15-L22) |
| Target `DOWN` with content-type or parse error | Prometheus 3 strict scrape protocol | Serve a valid `text/plain` or OpenMetrics content type; or set a fallback scrape protocol |
| No kube-state-metrics series | Component down or not scraped | `kubectl -n monitoring get pods`; Status → Targets |
| Alert stays `pending` | `for` not yet elapsed, or expression false | Run the expression in the Prometheus UI |
| Alert never reaches Alertmanager | Rule not loaded or wrong namespace/label | Status → Rules; ruleSelector setting |
| Grafana empty | Wrong data source, or no data yet | Check the Prometheus data source and the time range |
| etcd or scheduler targets down on kind | Control-plane components listen on localhost | Disable those monitors in values (done in the lab) |
| `helm install` times out | Slow image pulls or not enough memory | `kubectl -n monitoring get pods`; wait; allocate more RAM to Docker |
| Old PromQL returns different numbers | Prometheus 3 behaviour changes | Read the 3.0 migration notes |

## 10. Best practices

- **Pin chart versions** and read upgrade notes before bumping kube-prometheus-stack.
- **Ship monitors and rules with the application's chart** (C15-L18) so monitoring deploys with the code.
- **Alert on symptoms** (service unavailable, queue growing, crash loops, nodes not ready); keep cause-level metrics on dashboards.
- **Always add `for`** to avoid alerts on brief blips, and put a runbook link in annotations.
- **Use labels consistently** (`app`, `team`, `environment`) so selectors and routing stay simple.
- **Do not use metrics-server data for monitoring** or Prometheus for autoscaling without an adapter.
- **Use Grafana Alloy or the OpenTelemetry Collector for logs**; avoid retired Promtail and Grafana Agent, and the archived Kubernetes Dashboard.
- **Protect Grafana and Alertmanager** (authentication, no public exposure); never keep the lab password in a real environment.
- **Right-size retention and storage** for the cluster; for long-term storage and scale see C25.

## 11. Knowledge check

1. What is the difference between `kubectl logs POD` and `kubectl logs POD --previous`, and when do you need the second?
2. Name the six main components installed by kube-prometheus-stack and give one sentence on the job of each.
3. A ServiceMonitor exists but its target is missing in Prometheus. List four things you check, in order.
4. Which source would you use to answer each question: (a) how many restarts has a container had? (b) is a node's disk nearly full? (c) what is the request rate of `orders-api`? (d) how much CPU is a Pod using right now for `kubectl top`?
5. Explain what `for: 1m` does in an alert rule and what states an alert passes through.
6. Why do ServiceMonitors select Services rather than Pods, and when would you use a PodMonitor?
7. Why was Promtail and Grafana Agent guidance replaced, and what are the two current options for a node log agent?
8. Give two Prometheus 3.x changes that can break an old tutorial's queries or configuration.
9. Write a PromQL expression that is true when a Deployment `orders-api` has fewer available replicas than desired. (Use the metrics named in section 4.5.)

Answers are in `exercises/L26_answers.md`.

## 12. Practical assignment

Using the lab cluster:

1. Add a ServiceMonitor for `inventory-api` and a PodMonitor for `worker`; show both targets `UP` in Status → Targets.
2. Write a PrometheusRule `BrewbaseDeploymentUnavailable` that fires when any Deployment in `brewbase` has had fewer available replicas than desired for 2 minutes; test it by scaling a Deployment's image to a bad tag.
3. Build a Grafana dashboard with three panels: Pod restarts by Pod, available versus desired replicas for each Deployment, and node memory available. Export the dashboard JSON.
4. Write a one-page runbook for the alert from item 2: what it means, first three commands, likely causes (link back to events, logs, describe) and who to call.

Acceptance criteria: targets `UP`; the alert reaches `firing` in Alertmanager and resolves after the fix; dashboard JSON loads in Grafana; the runbook uses the signals from section 4.1. Hints: `exercises/L26_hints.md`; reference solution: `exercises/L26_solution.md`.

## 13. Lesson summary

- Start with events, logs (`--previous`, `-l`), `kubectl top` and conditions; they are fast but short-lived.
- metrics-server serves current values to `kubectl top` and the HPA; Prometheus stores history, powers dashboards and alerts.
- kube-prometheus-stack installs the Prometheus Operator, Prometheus, Alertmanager, Grafana, kube-state-metrics and node-exporter; pin its version.
- `ServiceMonitor` selects Services (labels, port name), `PodMonitor` selects Pods, `PrometheusRule` holds alerts; most missing-target problems are label and selector mismatches.
- kube-state-metrics reports object state, node-exporter reports host health, cAdvisor reports container usage.
- Prometheus 3 changed regex, ranges, scrape content-type handling and Alertmanager API support.
- Log agents run as DaemonSets; use Grafana Alloy or the OpenTelemetry Collector, not retired Promtail or Grafana Agent. Use Headlamp or k9s for live views; the Kubernetes Dashboard is archived.
- PromQL, alert design and tracing are in C25; SLOs are in C22. C15-L27 turns these signals into a troubleshooting method.

## 14. Further learning

- kube-prometheus (`kube_prometheus`): the Prometheus Operator project's stack and documentation, https://github.com/prometheus-operator/kube-prometheus (Prometheus Operator project).
- Kubernetes documentation (`k8s_docs`): "Logging Architecture" and "Metrics for Kubernetes system components", https://kubernetes.io/docs/home/ (Kubernetes project).
- A visual guide on troubleshooting Kubernetes deployments (`learnk8s_troubleshooting`), https://learnkube.com/troubleshooting-deployments (LearnKube).
- Optional: C25-L06 and C25-L16 for alert design and PromQL, and C22 for SLOs.
