---
id: C25-L16
title: "Monitoring Kubernetes with the Prometheus Operator"
course: C25
module: C25-M6
lesson_number: 16
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Managing Prometheus scrape configs for a Kubernetes cluster manually is impractical at scale. The Prometheus Operator extends Kubernetes with custom resources (`ServiceMonitor`, `PodMonitor`, `PrometheusRule`) that allow teams to declare what to scrape and what to alert on using Kubernetes manifests. This lesson deploys the kube-prometheus-stack (Prometheus Operator + Grafana + Alertmanager) and configures custom `ServiceMonitor` resources for Brewbase.

## 2. Prerequisites

- C25-L06: Recording rules and alerting rules
- C15-L05: Kubernetes deployments and services

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install kube-prometheus-stack via Helm and explain its components
2. Create a `ServiceMonitor` CRD to add a Brewbase service as a Prometheus scrape target
3. Create a `PrometheusRule` CRD to deploy alert rules without touching the Prometheus Pod
4. Query `kube-state-metrics` for Kubernetes object state (Deployment replicas, Pod status)
5. Use the Kubernetes-specific dashboards to identify node resource pressure and failing Pods

## 4. Conceptual explanation

### Kubernetes observability challenges

In Kubernetes, Pods are ephemeral. Their IP addresses change on restart. Services in front of Pods change endpoints dynamically. Static scrape configs cannot track this. The Prometheus Operator solves this by:

1. Using Kubernetes service discovery to discover Pods and Endpoints dynamically
2. Allowing teams to declare scrape targets as Kubernetes custom resources (`ServiceMonitor`, `PodMonitor`) — no Prometheus restart needed to add a new service

### kube-prometheus-stack components

Installed by Helm chart `prometheus-community/kube-prometheus-stack`:

| Component | Purpose |
|---|---|
| Prometheus Operator | Watches CRDs; generates Prometheus scrape config |
| Prometheus (StatefulSet) | Scrapes targets; stores metrics; evaluates rules |
| Alertmanager (StatefulSet) | Routes alerts |
| Grafana (Deployment) | Dashboards; pre-loaded with K8s dashboards |
| `kube-state-metrics` | Exposes Kubernetes API object state as metrics |
| `node-exporter` (DaemonSet) | Exposes Linux node metrics |
| `blackbox-exporter` | Synthetic probes |

### ServiceMonitor CRD

A `ServiceMonitor` selects a Kubernetes Service by label and configures how Prometheus scrapes the Pods behind it:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: brewbase-orders-api
  namespace: monitoring
  labels:
    release: prometheus   # must match Prometheus's serviceMonitorSelector
spec:
  namespaceSelector:
    matchNames:
      - brewbase
  selector:
    matchLabels:
      app: orders-api
      monitoring: "true"
  endpoints:
    - port: metrics         # named port on the Service
      path: /metrics
      interval: 15s
      scrapeTimeout: 10s
```

The Prometheus Operator watches for `ServiceMonitor` objects and generates the corresponding `scrape_config` entries in Prometheus's configuration, then triggers a Prometheus reload.

### PodMonitor CRD

Similar to ServiceMonitor but selects Pods directly (useful when there is no Service in front):

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PodMonitor
metadata:
  name: brewbase-worker
  namespace: monitoring
spec:
  namespaceSelector:
    matchNames: [brewbase]
  selector:
    matchLabels:
      app: worker
  podMetricsEndpoints:
    - port: metrics
      path: /metrics
      interval: 30s
```

### PrometheusRule CRD

Deploy recording rules and alert rules as Kubernetes manifests:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: brewbase-alerts
  namespace: monitoring
  labels:
    release: prometheus   # must match Prometheus's ruleSelector
spec:
  groups:
    - name: brewbase_alerts
      rules:
        - alert: OrdersApiDown
          expr: up{job="brewbase-orders-api"} == 0
          for: 1m
          labels:
            severity: critical
            team: platform
          annotations:
            summary: "Brewbase orders-api is down"
            runbook_url: "https://runbooks.internal/orders-api-down"

        - record: job:http_requests_total:rate5m
          expr: sum by(job) (rate(http_requests_total[5m]))
```

### kube-state-metrics — Kubernetes object state

`kube-state-metrics` exposes the state of Kubernetes API objects as metrics:

```promql
# Pods not ready
kube_pod_status_ready{condition="true"} == 0

# Deployment replicas available vs desired
kube_deployment_status_replicas_available
kube_deployment_spec_replicas

# Pods in CrashLoopBackOff
kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"} > 0

# Persistent Volume Claim capacity used
kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes

# Node conditions
kube_node_status_condition{condition="Ready", status="true"}

# Horizontal Pod Autoscaler current vs max replicas
kube_horizontalpodautoscaler_status_current_replicas
kube_horizontalpodautoscaler_spec_max_replicas
```

### Essential Kubernetes alerts

```yaml
# Alert: Pod CrashLoopBackOff
- alert: PodCrashLoopBackOff
  expr: kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"} > 0
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "Pod {{ $labels.pod }} is in CrashLoopBackOff"

# Alert: Node not ready
- alert: NodeNotReady
  expr: kube_node_status_condition{condition="Ready",status="true"} == 0
  for: 5m
  labels:
    severity: critical
  annotations:
    summary: "Node {{ $labels.node }} is not ready"

# Alert: Deployment not fully available
- alert: DeploymentNotAvailable
  expr: >
    kube_deployment_status_replicas_available
    / kube_deployment_spec_replicas < 0.5
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "Deployment {{ $labels.deployment }} has < 50% replicas available"

# Alert: HPA at max replicas (may need scaling)
- alert: HPAAtMaxReplicas
  expr: >
    kube_horizontalpodautoscaler_status_current_replicas
    == kube_horizontalpodautoscaler_spec_max_replicas
  for: 15m
  labels:
    severity: warning
  annotations:
    summary: "HPA {{ $labels.horizontalpodautoscaler }} is at max replicas"
```

## 5. Architecture and working principles

```mermaid
graph TD
    OPERATOR["Prometheus Operator\n(watches CRDs)"]
    SM["ServiceMonitor CRDs\n(brewbase namespace)"]
    PR["PrometheusRule CRDs\n(brewbase-alerts)"]
    PROM["Prometheus\n(auto-configured scrapes)"]
    KSM["kube-state-metrics"]
    NE["node-exporter\n(DaemonSet)"]
    GRAFANA["Grafana\n(K8s dashboards)"]

    SM -->|"watched by"| OPERATOR
    PR -->|"watched by"| OPERATOR
    OPERATOR -->|"generates config"| PROM
    PROM -->|"scrapes"| KSM
    PROM -->|"scrapes"| NE
    PROM --> GRAFANA

    style OPERATOR fill:#e65100,color:#fff
    style PROM fill:#1565c0,color:#fff
    style GRAFANA fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The ServiceMonitor that enabled per-team observability:** A platform team managed a 15-team organisation. Each team deployed microservices. Previously, the platform team had to add each new service to a central Prometheus config and restart Prometheus. After migrating to the Prometheus Operator, each team wrote their own `ServiceMonitor` as part of their service deployment Helm chart. New services were automatically scraped without platform team involvement. The platform team maintained the Prometheus Operator; each development team managed their own scrape configuration.

**The kube-state-metrics alert that caught the pending Pod:** A deployment had 3 replicas. One Pod went `Pending` due to insufficient memory on nodes. The `kube_pod_status_phase{phase="Pending"} > 0` alert fired after 5 minutes. Without this alert, the team would not have noticed until a user reported degraded performance (the remaining 2 replicas handled the load, masking the problem). The alert surfaced the resource pressure before it became a user-visible incident.

## 7. Technical demonstration

```bash
# Install kube-prometheus-stack via Helm
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm install prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  --set grafana.adminPassword=admin \
  --set prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues=false \
  --set prometheus.prometheusSpec.ruleNamespaceSelectorNilUsesHelmValues=false

# Check all components are running
kubectl get pods -n monitoring

# Port-forward Grafana
kubectl port-forward -n monitoring svc/prometheus-grafana 3000:80 &

# Port-forward Prometheus
kubectl port-forward -n monitoring svc/prometheus-kube-prometheus-prometheus 9090:9090 &

# Check kube-state-metrics targets
curl -s http://localhost:9090/api/v1/targets \
  | python3 -c "import sys,json; d=json.load(sys.stdin); \
    [print(t['labels']['job']) for t in d['data']['activeTargets'] if 'kube' in t['labels'].get('job','')]"

# Apply ServiceMonitor for Brewbase orders-api
kubectl apply -f - << 'EOF'
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: brewbase-orders-api
  namespace: monitoring
  labels:
    release: prometheus
spec:
  namespaceSelector:
    matchNames: [default]
  selector:
    matchLabels:
      app: orders-api
  endpoints:
    - port: metrics
      interval: 15s
EOF

# Verify the ServiceMonitor was picked up (target appears in Prometheus)
sleep 30
curl -s 'http://localhost:9090/api/v1/targets' \
  | python3 -c "import sys,json; d=json.load(sys.stdin); \
    [print(t['labels']['job'], t['health']) for t in d['data']['activeTargets'] \
    if 'orders' in t['labels'].get('job','')]"

# Apply PrometheusRule for Brewbase alerts
kubectl apply -f - << 'EOF'
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: brewbase-alerts
  namespace: monitoring
  labels:
    release: prometheus
spec:
  groups:
    - name: brewbase
      rules:
        - alert: OrdersApiDown
          expr: up{job="brewbase-orders-api"} == 0
          for: 1m
          labels:
            severity: critical
EOF

# Check the rule was loaded
curl -s http://localhost:9090/api/v1/rules | python3 -m json.tool | grep OrdersApiDown
```

## 8. Hands-on lab

**Lab C25-LAB16: Deploy kube-prometheus-stack on a local cluster**

Requirements: `minikube`, `kind`, or `k3d` local Kubernetes cluster.

1. Install kube-prometheus-stack with Helm.
2. Verify all components are running (`kubectl get pods -n monitoring`).
3. Deploy a minimal Brewbase orders-api to the `default` namespace (or use a stub deployment with a `/metrics` endpoint).
4. Create a `ServiceMonitor` for orders-api and verify it appears as a target in Prometheus.
5. Create a `PrometheusRule` with the `OrdersApiDown` and `PodCrashLoopBackOff` alerts.
6. Scale the orders-api deployment to 0 replicas and verify the `OrdersApiDown` alert fires within 2 minutes.
7. Write a PromQL query using `kube_deployment_status_replicas_available` to show available vs desired replicas for all Deployments in the `default` namespace.

**Success criteria:**
- All kube-prometheus-stack Pods running
- orders-api ServiceMonitor creates active target in Prometheus
- PrometheusRule alerts visible on Prometheus /alerts page
- Alert fires when orders-api deployment scaled to 0
- kube-state-metrics query returns replica counts

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| `ServiceMonitor` label does not match Prometheus's `serviceMonitorSelector` | ServiceMonitor is ignored | Add `release: prometheus` label to ServiceMonitor (matches default kube-prometheus-stack selector) |
| Service does not have a named port matching ServiceMonitor's `port` field | Scrape target missing | Add `name: metrics` to the Service's port definition |
| `PrometheusRule` label does not match `ruleSelector` | Rules not loaded | Add `release: prometheus` label to PrometheusRule |
| `serviceMonitorSelectorNilUsesHelmValues=true` (default) | Only ServiceMonitors with the Helm release label are picked up | Set `serviceMonitorSelectorNilUsesHelmValues=false` to pick up ServiceMonitors from any namespace |
| kube-state-metrics Pod in `Pending` | Node resource constraints | Check node capacity; kube-state-metrics requires minimal resources but must be scheduled |

## 10. Best practices

1. **Namespace ServiceMonitors by team** — each team creates their own `ServiceMonitor` as part of their service Helm chart; the platform team manages the Prometheus Operator; no central coordination required.
2. **Use `PrometheusRule` for all alert rules** — never manually edit Prometheus alert rule files; deploy rules via Kubernetes manifests that go through Git and CI/CD.
3. **Enable `alertmanagerConfigSelector`** — allow teams to deploy their own `AlertmanagerConfig` CRDs to route their alerts to their Slack channels without touching the central Alertmanager config.
4. **Monitor kube-state-metrics itself** — if it goes down, all Kubernetes object alerts become blind; alert on `kube_state_metrics_list_errors_total > 0`.
5. **Set `prometheus.prometheusSpec.retention` in Helm values** — default retention is 10 days; set explicitly to match your incident investigation window.

## 11. Knowledge check

1. The Prometheus Operator's `ServiceMonitor` CRD allows:

   a) Defining Kubernetes Services that do not need a Deployment
   b) Declaring a Prometheus scrape configuration as a Kubernetes manifest that the Operator watches and translates into Prometheus scrape configs — when a team creates a `ServiceMonitor` for their service, the Operator detects it, generates the appropriate `kubernetes_sd_configs` and `relabel_configs`, and signals Prometheus to reload; the team never needs to touch the central Prometheus configuration or restart Prometheus; this enables self-service observability where each team manages their own scrape config
   c) Creating a Kubernetes Service that exposes Prometheus metrics
   d) Restricting which namespaces Prometheus can scrape

2. `kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"} > 0` fires when:

   a) A Pod restarts more than 5 times in 10 minutes
   b) A container within a Pod is currently in the waiting state with reason `CrashLoopBackOff` — this means the container started, exited with an error, and Kubernetes is waiting before restarting it again (the wait time increases exponentially); the metric is set by `kube-state-metrics` based on the Kubernetes API Pod status; it fires immediately when any container enters this state, allowing the team to investigate before the restart loop exhausts the backoff window
   c) A Pod's CPU is throttled due to CrashLoop
   d) A Pod was manually stopped by an operator

3. The `serviceMonitorSelectorNilUsesHelmValues=false` Helm value is needed because:

   a) It disables the default Prometheus scrape configs
   b) By default, kube-prometheus-stack configures Prometheus to only watch `ServiceMonitor` objects that have a `release: <helm-release-name>` label; if a team creates a `ServiceMonitor` without that label (e.g., in their own service Helm chart), it is silently ignored; setting `serviceMonitorSelectorNilUsesHelmValues=false` removes the selector restriction, causing Prometheus to watch all `ServiceMonitor` objects in the allowed namespaces regardless of labels
   c) It allows ServiceMonitors to be created in any namespace
   d) It enables automatic rule reload without Prometheus restart

4. `kube_deployment_status_replicas_available / kube_deployment_spec_replicas < 0.5` alerts when:

   a) A Deployment has more replicas than specified
   b) The fraction of available replicas to desired replicas is below 50% — if a Deployment specifies 4 replicas and 3 are unavailable (Pending, CrashLooping, or failed to schedule), `available/desired = 1/4 = 0.25 < 0.5`, so the alert fires; this catches partial outages where the service is still running but degraded; pair with `for: 5m` to avoid alerting on brief rolling deployment windows
   c) A Deployment has not been updated in 30 days
   d) The Deployment's CPU request exceeds 50% of node capacity

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the kube-prometheus-stack lab environment, write a `PrometheusRule` manifest that implements the five core service alerts (ServiceDown, HighErrorRate, SlowP99Latency, DiskFilling, SSLCertExpiringSoon) from L06, adapted for Kubernetes label conventions (using `namespace` and `pod` labels). Apply the manifest and verify all five rules appear in Prometheus.
2. Research the `AlertmanagerConfig` CRD. Write an `AlertmanagerConfig` manifest that routes all alerts with `team=platform` and `severity=critical` to a Slack channel named `#alerts-platform-critical`. How does `AlertmanagerConfig` merge with the global Alertmanager configuration? What constraints does it have compared to the global configuration?
3. The kube-prometheus-stack includes pre-built Grafana dashboards for Kubernetes. Using the Kubernetes/Pods dashboard, identify: (a) which Pod is using the most memory, (b) which Pod has restarted the most times in the last hour, (c) which namespace uses the most CPU. Document the PromQL queries behind each panel (use the Grafana panel Inspector to view the query).

## 13. Lesson summary

The Prometheus Operator extends Kubernetes with `ServiceMonitor`, `PodMonitor`, and `PrometheusRule` CRDs. Teams declare their scrape targets and alert rules as Kubernetes manifests without touching Prometheus's central config. kube-prometheus-stack installs the full monitoring stack (Prometheus Operator, Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter) via one Helm chart. `kube-state-metrics` exposes Kubernetes object state (Pod phases, Deployment replicas, Node conditions) as Prometheus metrics. Essential Kubernetes alerts cover CrashLoopBackOff, NodeNotReady, DeploymentNotAvailable, and HPAAtMaxReplicas.

## 14. Further learning

- [Prometheus Operator documentation](https://prometheus-operator.dev/)
- [kube-prometheus-stack Helm chart](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack)
- [kube-state-metrics metrics reference](https://github.com/kubernetes/kube-state-metrics/blob/main/docs/metrics/workload/deployment-metrics.md)
- [AlertmanagerConfig CRD](https://prometheus-operator.dev/docs/developer/alerting/)
