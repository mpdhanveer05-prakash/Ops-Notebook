# C15-LAB26 Monitor Brewbase and the cluster

> Lesson: C15-L26 Observability hooks and a cluster monitoring stack · Tier: `local-k8s` · Cost: free · About 120 minutes · Status: draft

## Objective

Install kube-prometheus-stack with a trimmed values file, scrape stand-in Brewbase services through ServiceMonitors and a PodMonitor, build a small Grafana dashboard, add a PrometheusRule for crash-looping Pods, then enable the Brewbase failure switch `WORKER_CRASH_RATE` and watch the alert fire in Alertmanager.

## Environment and cost

Ubuntu 24.04 with Docker Engine and internet access. About 3 GB RAM and 2 GB of downloads. The scripts install `kind`, `kubectl` and Helm v4.3.2 into `~/.local/bin` if missing. Public images only. The Grafana password in `values.yaml` is a lab-only value. No accounts, no paid services.

## Prerequisites

C15-L26 read (sections 4 and 7), C15-L24 (metrics), C15-L17 (Helm).

## Tools and versions

kind v0.33.0, Kubernetes v1.37.0, Helm v4.3.2, chart `prometheus-community/kube-prometheus-stack` 93.3.1. **Status:** manifests parsed offline, scripts syntax-checked; **not run** against Docker or in CI. The stand-in services serve a static metrics file; their values are not real traffic.

## What you will build

```text
monitoring: kps operator, Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter
brewbase:   orders-api, inventory-api (ServiceMonitors), worker (PodMonitor, WORKER_CRASH_RATE switch), PrometheusRule WorkerCrashLooping
monitoring: ConfigMap brewbase-dashboard (Grafana sidecar)
```

## Steps

1. **Install.** `bash setup.sh` (about 5 to 8 minutes). Expected: the Helm release `kps` deployed and three Brewbase Deployments rolled out.
2. **Look at first-line signals.** `kubectl -n monitoring get pods`, `kubectl get events -A --sort-by=.lastTimestamp | tail`, `kubectl top pods -A` (needs metrics-server; not installed here, so note the error and say what it means).
3. **Open the UIs.** `kubectl -n monitoring port-forward svc/kps-prometheus 9090` and browse to Status, Targets; `kubectl -n monitoring port-forward svc/kps-grafana 3000:80` (user `admin`, password from `files/values.yaml`).
4. **Wire the APIs.** Write ServiceMonitors for `orders-api` and `inventory-api` and a PodMonitor for `worker` (compare with `files/monitors.yaml` afterwards). Targets should appear within a minute. If not, apply the five checks of lesson section 4.4.
5. **Dashboard.** Apply `files/dashboard.yaml` (or build your own panels: request rate, restarts by Pod, queue depth) and open it in Grafana.
6. **Alert.** Add the PrometheusRule from section 4.5, then enable the failure switch: `kubectl -n brewbase set env deploy/worker WORKER_CRASH_RATE=1`. Watch `kubectl -n brewbase get pods -w` (CrashLoopBackOff), Status, Rules in Prometheus, then Alertmanager at `kubectl -n monitoring port-forward svc/kps-alertmanager 9093`.
7. **Check.** `bash check.sh`. `bash solution.sh` performs steps 4 to 6. Reset with `kubectl -n brewbase set env deploy/worker WORKER_CRASH_RATE=0`.

## Validation

`check.sh` verifies that the operator, kube-state-metrics and Grafana are rolled out, that at least three Brewbase targets are `up`, that kube-state-metrics series exist, that the PrometheusRule and dashboard ConfigMap exist, that Prometheus loaded `WorkerCrashLooping`, that the failure switch is on and that Alertmanager holds the alert (waiting up to two minutes). It prints `PASS`/`FAIL` and exits non-zero on failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `helm` times out | Image pulls or memory | `kubectl -n monitoring get pods`; give Docker more RAM |
| Target missing | Selector, port name or Prometheus selection problem | Lesson section 4.4 checklist |
| Target DOWN, content-type error | Prometheus 3 strict scrape handling | Make the endpoint return a valid `text/plain` type |
| Alert pending for long | `for` not elapsed or restarts below the threshold | Run the expression in Prometheus; wait for more restarts |
| No Grafana dashboard | Sidecar label or namespace | ConfigMap needs label `grafana_dashboard=1` in `monitoring` |

## Cleanup

`bash cleanup.sh` deletes the cluster and the Helm release with it.

## Stretch goals

- Deploy the OpenTelemetry Collector (or Grafana Alloy) as a DaemonSet that reads `/var/log/pods` and prints to its own debug exporter; find the Brewbase worker's crash lines in its output.
- Add a rule for Pods stuck `Pending` for 5 minutes using `kube_pod_status_phase`.
- Install k9s or Headlamp and compare their view of the crash loop with the dashboard.
