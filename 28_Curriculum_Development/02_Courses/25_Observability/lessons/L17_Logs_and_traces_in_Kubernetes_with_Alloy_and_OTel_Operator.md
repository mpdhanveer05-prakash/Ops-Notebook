---
id: C25-L17
title: "Logs and traces in Kubernetes with Alloy and the OpenTelemetry Operator"
course: C25
module: C25-M6
lesson_number: 17
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 110
---

## 1. Lesson introduction

In Kubernetes, every Pod's stdout/stderr is written to files on the node. Collecting those logs and injecting trace context automatically requires an agent on every node. This lesson deploys Grafana Alloy as a DaemonSet for log collection and the OpenTelemetry Operator for automatic trace instrumentation injection (auto-instrumentation without modifying Pod specs). It also covers adding Kubernetes metadata to logs and traces.

## 2. Prerequisites

- C25-L10: Loki and Grafana Alloy
- C25-L16: Prometheus Operator

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy Grafana Alloy as a Kubernetes DaemonSet that tails Pod logs and ships to Loki
2. Configure the Alloy pipeline to add Kubernetes namespace, pod, and container labels to log streams
3. Deploy the OpenTelemetry Operator and create an `Instrumentation` CRD for auto-instrumentation injection
4. Annotate a Deployment to trigger auto-instrumentation without changing application code
5. Query Loki for Kubernetes Pod logs using namespace and pod labels

## 4. Conceptual explanation

### How Kubernetes logs work

When a Pod writes to stdout/stderr, the container runtime (containerd) writes the data to log files on the host node at:
```
/var/log/pods/<namespace>_<pod-name>_<uid>/<container-name>/<n>.log
```

The format is JSON (containerd):
```json
{"log":"order created\n","stream":"stdout","time":"2026-11-24T10:00:00Z"}
```

A DaemonSet collector on every node tails these files and ships logs to Loki.

### Alloy DaemonSet for Kubernetes logs

Alloy uses the `discovery.kubernetes` component to discover Pods and get their metadata from the Kubernetes API, then tails their log files using `loki.source.kubernetes`:

```alloy
// alloy/k8s-config.alloy

// Discover all Pods in the cluster
discovery.kubernetes "pods" {
  role = "pod"
}

// Add Kubernetes metadata labels to each log stream
discovery.relabel "pod_logs" {
  targets = discovery.kubernetes.pods.targets

  rule {
    source_labels = ["__meta_kubernetes_namespace"]
    target_label  = "namespace"
  }

  rule {
    source_labels = ["__meta_kubernetes_pod_name"]
    target_label  = "pod"
  }

  rule {
    source_labels = ["__meta_kubernetes_pod_container_name"]
    target_label  = "container"
  }

  rule {
    source_labels = ["__meta_kubernetes_pod_label_app"]
    target_label  = "app"
  }

  // Extract the log file path for the pod+container combination
  rule {
    source_labels = [
      "__meta_kubernetes_pod_uid",
      "__meta_kubernetes_pod_container_name",
    ]
    separator     = "/"
    target_label  = "__path__"
    replacement   = "/var/log/pods/*$1/*.log"
  }
}

// Tail the discovered log files
loki.source.file "pod_logs" {
  targets    = discovery.relabel.pod_logs.output
  forward_to = [loki.process.k8s_logs.receiver]
}

// Parse and enrich
loki.process "k8s_logs" {
  forward_to = [loki.write.loki.receiver]

  // Parse the outer containerd JSON wrapper
  stage.cri {}

  // Try to parse the inner log line as JSON
  stage.json {
    expressions = {
      level    = "level",
      msg      = "msg",
      trace_id = "trace_id",
    }
  }

  // If a 'level' field was extracted, use it as a Loki label
  stage.labels {
    values = {
      level = "",
    }
  }

  // Drop kube-system logs (noise reduction)
  stage.match {
    selector = "{namespace=\"kube-system\"}"
    action   = "drop"
  }
}

// Write to Loki
loki.write "loki" {
  endpoint {
    url = "http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/push"
  }
}
```

### Alloy DaemonSet Kubernetes manifest

```yaml
# alloy/alloy-daemonset.yml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: alloy
  namespace: monitoring
spec:
  selector:
    matchLabels:
      app: alloy
  template:
    metadata:
      labels:
        app: alloy
    spec:
      serviceAccountName: alloy
      containers:
        - name: alloy
          image: grafana/alloy:v1.3.0
          args:
            - run
            - --server.http.listen-addr=0.0.0.0:12345
            - /etc/alloy/config.alloy
          volumeMounts:
            - name: config
              mountPath: /etc/alloy
            - name: varlog
              mountPath: /var/log
              readOnly: true
          ports:
            - name: http-metrics
              containerPort: 12345
      volumes:
        - name: config
          configMap:
            name: alloy-config
        - name: varlog
          hostPath:
            path: /var/log
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: alloy
  namespace: monitoring
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: alloy
rules:
  - apiGroups: [""]
    resources: ["nodes", "nodes/proxy", "services", "endpoints", "pods", "namespaces"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: alloy
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: alloy
subjects:
  - kind: ServiceAccount
    name: alloy
    namespace: monitoring
```

### OpenTelemetry Operator — auto-instrumentation injection

The OpenTelemetry Operator watches for Pods with specific annotations and injects an init container that installs the OTel auto-instrumentation agent, then sets environment variables to enable it.

**Install the OTel Operator:**
```bash
kubectl apply -f https://github.com/open-telemetry/opentelemetry-operator/releases/download/v0.100.0/opentelemetry-operator.yaml
```

**Create an `Instrumentation` CRD:**
```yaml
apiVersion: opentelemetry.io/v1alpha1
kind: Instrumentation
metadata:
  name: brewbase-instrumentation
  namespace: brewbase
spec:
  exporter:
    endpoint: http://otel-collector.monitoring.svc.cluster.local:4317
  propagators:
    - tracecontext
    - baggage
  sampler:
    type: parentbased_traceidratio
    argument: "0.1"    # 10% sample rate; override per Deployment
  python:
    env:
      - name: OTEL_EXPORTER_OTLP_ENDPOINT
        value: http://otel-collector.monitoring.svc.cluster.local:4317
  nodejs:
    env:
      - name: OTEL_EXPORTER_OTLP_ENDPOINT
        value: http://otel-collector.monitoring.svc.cluster.local:4317
  java:
    env:
      - name: OTEL_EXPORTER_OTLP_ENDPOINT
        value: http://otel-collector.monitoring.svc.cluster.local:4317
```

**Annotate a Deployment to inject instrumentation:**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
  namespace: brewbase
spec:
  template:
    metadata:
      annotations:
        instrumentation.opentelemetry.io/inject-python: "brewbase/brewbase-instrumentation"
    spec:
      containers:
        - name: orders-api
          image: brewbase/orders-api:latest
          # No OTel SDK code required in the container — the Operator injects it
```

The Operator adds an init container that installs the OTel Python agent and sets `PYTHONPATH`, `OTEL_SERVICE_NAME`, and other environment variables automatically.

### Loki queries for Kubernetes logs

```logql
# All logs from the brewbase namespace
{namespace="brewbase"}

# Error logs from orders-api pod
{namespace="brewbase", app="orders-api", level="error"}

# All logs from a specific pod
{pod="orders-api-6b9f7d8c4-xk2pq"}

# Find a specific trace across all services in the namespace
{namespace="brewbase"} | json | trace_id = "4bf92f3577b34da6a3c"

# Slow requests across all Brewbase services
{namespace="brewbase"} | json | duration_ms > 1000

# Rate of error logs per service
sum by(app) (rate({namespace="brewbase", level="error"}[5m]))
```

## 5. Architecture and working principles

```mermaid
graph TD
    PODS["Brewbase Pods\n(orders-api, inventory-api, worker)"]
    LOGFILES["/var/log/pods/\n(node log files)"]
    ALLOY["Alloy DaemonSet\n(one per node)"]
    LOKI["Loki\n(log store)"]
    OTELOP["OTel Operator\n(injects SDK agent)"]
    COLLECTOR["OTel Collector\n(receives traces)"]
    TEMPO["Grafana Tempo\n(trace store)"]

    PODS -->|"stdout/stderr"| LOGFILES
    LOGFILES -->|"file tail"| ALLOY
    ALLOY -->|"k8s labels + push"| LOKI
    OTELOP -->|"init container inject"| PODS
    PODS -->|"OTLP traces"| COLLECTOR
    COLLECTOR -->|"OTLP"| TEMPO

    style ALLOY fill:#1565c0,color:#fff
    style OTELOP fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The DaemonSet that surfaced the OOMKilled pods:** A DaemonSet Alloy collector picked up logs from all pods including the Kubernetes events (via a sidecar that read from the K8s events API). The logs showed 20 `OOMKilled` events on orders-api pods over 24 hours that were not reflected in any existing alert. The team had configured CPU limits but not memory limits; the pods were repeatedly killed and restarted. The pattern was invisible in metrics because restarted pods appeared healthy. The logs (with `container_status_last_terminated_reason=OOMKilled`) surfaced it.

**The OTel Operator that instrumented 15 services without code changes:** A team had 15 Python and Java microservices deployed on Kubernetes. None had OTel instrumentation. The platform team deployed the OTel Operator and an `Instrumentation` CRD. Each service team added one annotation to their Deployment manifest. After a rolling restart, all 15 services emitted OTLP traces. Total time: 2 hours, mostly for deployments to roll. Without the Operator, each team would have needed code changes, library additions, and SDK configuration.

## 7. Technical demonstration

```bash
# Install OpenTelemetry Operator (requires cert-manager)
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.14.5/cert-manager.yaml
# Wait for cert-manager
kubectl wait --for=condition=available deployment/cert-manager-webhook \
  -n cert-manager --timeout=120s
# Install OTel Operator
kubectl apply -f https://github.com/open-telemetry/opentelemetry-operator/releases/download/v0.100.0/opentelemetry-operator.yaml

# Wait for operator
kubectl wait --for=condition=available deployment/opentelemetry-operator-controller-manager \
  -n opentelemetry-operator-system --timeout=120s

# Apply the Instrumentation CRD
kubectl apply -f brewbase-instrumentation.yaml

# Check the instrumentation resource
kubectl get instrumentation -n brewbase

# Apply to a Deployment by adding the annotation
kubectl patch deployment orders-api -n brewbase \
  --type=json \
  -p='[{"op":"add","path":"/spec/template/metadata/annotations/instrumentation.opentelemetry.io~1inject-python","value":"brewbase/brewbase-instrumentation"}]'

# Wait for rollout
kubectl rollout status deployment/orders-api -n brewbase

# Check that the init container was injected
kubectl get pod -l app=orders-api -n brewbase -o jsonpath='{.items[0].spec.initContainers[*].name}'

# Verify OTEL environment variables were injected
kubectl exec -n brewbase deployment/orders-api -- env | grep OTEL

# Query Loki for Brewbase logs
curl -sG http://localhost:3100/loki/api/v1/query_range \
  --data-urlencode 'query={namespace="brewbase"}' \
  --data-urlencode 'limit=5' \
  | python3 -m json.tool | head -30
```

## 8. Hands-on lab

**Lab C25-LAB17: Deploy Alloy DaemonSet and OTel Operator**

1. Deploy Grafana Alloy as a DaemonSet using the manifest above with the RBAC resources.
2. Verify Alloy is running on all nodes (`kubectl get pods -n monitoring -l app=alloy`).
3. Confirm Brewbase Pod logs appear in Loki with correct `namespace`, `pod`, and `app` labels.
4. Install the OTel Operator and create the `brewbase-instrumentation` Instrumentation CRD.
5. Add the Python auto-instrumentation annotation to the orders-api Deployment. After rollout, verify the init container is present (`kubectl describe pod`).
6. Check that OTLP traces from orders-api appear in Tempo (the Operator should configure the OTLP endpoint automatically via the Instrumentation CRD).
7. Write a LogQL query that finds all Brewbase error logs from the last 15 minutes grouped by container name.

**Success criteria:**
- Alloy DaemonSet has one pod per node
- Loki streams from brewbase namespace include `namespace`, `pod`, `container` labels
- OTel Operator running in `opentelemetry-operator-system` namespace
- Init container visible in orders-api pod spec
- OTLP traces from orders-api visible in Tempo

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Alloy lacks RBAC to list pods | `discovery.kubernetes` returns empty target list | Create ClusterRole with `get/list/watch` on `pods`, `namespaces`, `nodes`; bind to Alloy ServiceAccount |
| Alloy does not mount `/var/log` as host path | Cannot read pod log files | Mount `/var/log` from the host node with `hostPath` volume |
| OTel Operator annotation uses wrong CRD reference format | Operator ignores the annotation | Format: `instrumentation.opentelemetry.io/inject-python: "namespace/name"` — namespace/name of the Instrumentation CRD |
| cert-manager not installed before OTel Operator | Webhook TLS certificate fails; Operator not ready | Install cert-manager first; wait for all cert-manager Pods ready before installing Operator |
| `stage.cri {}` used but logs are Docker format | Parsing fails; outer JSON wrapper appears as log line | Use `stage.docker {}` for Docker format; `stage.cri {}` for containerd (Kubernetes default) |

## 10. Best practices

1. **Drop kube-system logs in the pipeline** — kube-system workloads generate high volumes of repetitive operational logs that rarely help application debugging; drop them with `stage.match` to reduce Loki ingestion volume.
2. **Use `discovery.kubernetes` roles correctly** — `role = "pod"` for pod-level discovery; `role = "endpoints"` for service endpoint discovery (better for scrape targets).
3. **Apply OTel Operator instrumentation to test/staging first** — auto-instrumentation adds latency and memory overhead; validate performance impact before rolling to production.
4. **Set `sampler.argument: "0.1"` in the Instrumentation CRD as the default** — 10% sample rate is a reasonable default; override per service with `OTEL_TRACES_SAMPLER_ARG` environment variable.
5. **Store Alloy configuration in a ConfigMap** — changes to Alloy configuration are deployed by updating the ConfigMap and rolling the DaemonSet; version-control the ConfigMap as YAML in Git.

## 11. Knowledge check

1. Grafana Alloy in a Kubernetes DaemonSet collects logs by:

   a) Connecting to each application Pod via exec and reading stdout directly
   b) Mounting `/var/log` from the host node and tailing the pod log files that the container runtime (containerd) writes there — the `discovery.kubernetes` component connects to the Kubernetes API to list all Pods and retrieve their metadata (namespace, pod name, container name, labels); `discovery.relabel` enriches each target with these metadata values as Loki labels; `loki.source.file` tails the actual log files at the paths derived from the Pod UID and container name
   c) Using a sidecar container in every Pod to forward logs
   d) Reading logs from the Kubernetes API server's log endpoint

2. The OpenTelemetry Operator's `Instrumentation` CRD with annotation `inject-python` on a Pod:

   a) Modifies the application code in the container image
   b) Adds an init container to the Pod that installs the OTel Python auto-instrumentation package, then sets environment variables (`PYTHONPATH`, `OTEL_SERVICE_NAME`, `OTEL_EXPORTER_OTLP_ENDPOINT`) that cause the application to load the OTel agent on startup; the application code requires no changes; the agent patches Python libraries (Flask, requests, SQLAlchemy) at import time to create spans automatically; the init container approach means the instrumentation is applied at Pod startup without changing the container image
   c) Rebuilds the container image to include the OTel SDK
   d) Runs the OTel SDK in a separate sidecar container

3. The `stage.cri {}` Alloy pipeline stage differs from `stage.docker {}` because:

   a) `stage.cri {}` is only compatible with Kubernetes; `stage.docker {}` works everywhere
   b) Kubernetes uses containerd (CRI = Container Runtime Interface) as the default container runtime; it writes log files in a different JSON format from Docker: `{"log":"...","stream":"stdout","time":"..."}` for Docker versus `2026-11-24T10:00:00Z stdout F log-line-content` for CRI; `stage.docker {}` parses the Docker JSON format; `stage.cri {}` parses the CRI space-delimited format; using the wrong stage causes parsing failures and the outer wrapper appearing as the log line content
   c) `stage.cri {}` supports high-cardinality labels; `stage.docker {}` does not
   d) `stage.docker {}` is deprecated; `stage.cri {}` replaces it for all formats

4. The ClusterRole for Alloy requires `get/list/watch` on `pods` and `namespaces` because:

   a) Alloy needs to restart Pods when log parsing fails
   b) The `discovery.kubernetes "pods"` component connects to the Kubernetes API server to list all Pods and watch for changes (new Pods starting, Pods terminating) so it can update its set of log file targets dynamically; without this RBAC permission, the Kubernetes API server denies the discovery request and Alloy cannot determine which Pod log files exist; without namespace read permission, Alloy cannot map Pod UID paths to namespace/pod-name labels
   c) Alloy writes log counts back to Pod annotations
   d) Alloy requires Pod exec permission to read in-memory log buffers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using `discovery.relabel` rules, add an Alloy pipeline stage that promotes the Kubernetes label `app.kubernetes.io/version` to a Loki label `version`. Show what changes in the Loki stream selector for logs that have this label. What is the trade-off in adding `version` as a Loki label (how many unique values would it create for a service that deploys weekly)?
2. The OTel Operator supports `resource.attributes` in the `Instrumentation` CRD to inject resource attributes into all spans from the instrumented service. Write an `Instrumentation` CRD that injects `deployment.environment=production`, `service.namespace=brewbase`, and reads `service.version` from the Pod's environment variable `APP_VERSION`. Show how these attributes appear in Tempo's trace view.
3. Alloy's `loki.source.kubernetes_events` component can collect Kubernetes events (Pod evictions, OOMKills, node pressure) as log lines in Loki. Research this component. Write the Alloy configuration block that collects events from all namespaces and ships them to Loki with the label `job="k8s-events"`. What events would you alert on using a LogQL metric query? Write the alert expression for OOMKill events.

## 13. Lesson summary

Alloy deployed as a DaemonSet tails Pod log files from `/var/log/pods/` using `discovery.kubernetes` for Pod metadata enrichment. The `stage.cri {}` stage parses the containerd log format. RBAC must grant Alloy `list/watch` on pods and namespaces. The OTel Operator auto-instrumentation injection adds an init container to annotated Pods that installs the OTel agent and configures the exporter endpoint — no application code changes required. LogQL queries using `namespace`, `pod`, `app`, and `level` labels enable effective Kubernetes log investigation. Dropping kube-system logs reduces Loki volume.

## 14. Further learning

- [Grafana Alloy — Kubernetes components](https://grafana.com/docs/alloy/latest/reference/components/discovery.kubernetes/)
- [OpenTelemetry Operator documentation](https://opentelemetry.io/docs/kubernetes/operator/)
- [OTel Instrumentation CRD reference](https://github.com/open-telemetry/opentelemetry-operator/blob/main/docs/api/instrumentations.md)
- [Loki Kubernetes log collection](https://grafana.com/docs/loki/latest/send-data/alloy/kubernetes-logs/)
