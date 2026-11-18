# C15-L26 Observability hooks and a cluster monitoring stack: knowledge check answers

1. `kubectl logs POD` shows the output of the **current** container instance; `--previous` shows the output of the last **terminated** instance. You need the second after a restart or in `CrashLoopBackOff`, because the current instance has just started and has little or no output while the previous one holds the error.

2. Prometheus Operator: watches the monitoring custom resources and generates configuration. Prometheus: scrapes targets, stores time series, evaluates rules. Alertmanager: groups, silences and routes alerts. Grafana: dashboards over Prometheus. kube-state-metrics: exposes Kubernetes object state as metrics (restarts, replicas, node conditions). node-exporter: exposes host (node) CPU, memory, disk and network metrics.

3. In order: (1) the ServiceMonitor `selector` matches the labels on the **Service** (`kubectl get svc --show-labels`); (2) `port` is the Service port **name**, not the number; (3) the Service has ready endpoints (`kubectl get endpointslices` or `get pods`); (4) Prometheus is allowed to select the ServiceMonitor (its namespace and labels versus `serviceMonitorSelector` and `...NilUsesHelmValues`); then the Prometheus UI Status pages (Targets, Service Discovery). Credit any sensible order that covers those.

4. (a) kube-state-metrics (`kube_pod_container_status_restarts_total`) or `kubectl describe pod`. (b) node-exporter (filesystem metrics). (c) the application's own `/metrics` scraped by Prometheus. (d) metrics-server (`kubectl top` uses the resource metrics API).

5. `for: 1m` requires the expression to be continuously true for one minute before the alert fires, which filters brief blips. States: inactive (expression false), pending (true, `for` not yet elapsed), firing (true for the whole `for`, sent to Alertmanager); it returns to inactive when the expression becomes false (and Alertmanager marks it resolved).

6. A ServiceMonitor selects Services and then the endpoints behind them, which works for anything that already has a Service. Use a PodMonitor for Pods that have no Service (workers, DaemonSets, batch Pods) so Prometheus discovers the Pods directly by their labels and named container ports.

7. Grafana Agent and Promtail reached end of life (Grafana Agent's repository archived in 2026, Promtail end of life in March 2026), and Grafana Alloy replaces both. The two current options for a node log agent are Grafana Alloy and the OpenTelemetry Collector (with the `filelog` receiver), each run as a DaemonSet.

8. Any two: regular expression `.` now matches newlines; range selectors are left-open so boundary samples change results of `rate()`/`increase()` on small windows; histogram `le` label values are normalised (for example `le="1.0"`); Alertmanager API v1 support was removed (v2 only); stricter scrape Content-Type handling can make targets fail; some flags and feature flags were removed or renamed.

9. `kube_deployment_spec_replicas{deployment="orders-api"} > kube_deployment_status_replicas_available{deployment="orders-api"}`. (Add `namespace` matchers in practice; an alert would add `for: 2m`.)
