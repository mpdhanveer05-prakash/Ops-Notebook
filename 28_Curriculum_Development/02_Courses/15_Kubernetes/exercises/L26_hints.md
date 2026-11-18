# C15-L26 Observability hooks and a cluster monitoring stack: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: monitors</summary>

Copy `orders-api` ServiceMonitor from `files/monitors.yaml` and change the names and labels for `inventory-api`. For the worker there is no Service: use a PodMonitor with `podMetricsEndpoints` and the **container port name** `metrics`.
</details>

<details>
<summary>Hint 2: the alert rule</summary>

`kube_deployment_spec_replicas{namespace="brewbase"} > kube_deployment_status_replicas_available{namespace="brewbase"}` with `for: 2m`. Both sides carry the same labels (`deployment`, `namespace`), so PromQL matches them one to one. Test the expression in the Prometheus UI before wrapping it in a rule. Trigger it with `kubectl -n brewbase set image deploy/orders-api orders-api=docker.io/library/busybox:does-not-exist`; a rolling update with a bad image leaves available below desired only if `maxUnavailable` allows; if the alert does not fire, scale to 2 first.
</details>

<details>
<summary>Hint 3: the dashboard</summary>

Create panels in the Grafana UI with the queries from `files/dashboard.yaml`, then use Dashboard settings, JSON Model to export. Node memory: `node_memory_MemAvailable_bytes`.
</details>

<details>
<summary>Hint 4: the runbook</summary>

Use the four first-line signals: `kubectl get events`, `kubectl describe deploy`, `kubectl logs --previous`, `kubectl rollout history`. Add what the alert means to users and the rollback command.
</details>
