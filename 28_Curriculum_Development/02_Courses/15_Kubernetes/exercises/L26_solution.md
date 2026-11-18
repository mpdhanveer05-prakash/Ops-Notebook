# C15-L26 Observability hooks and a cluster monitoring stack: reference solution and marking notes

Not run against a cluster during authoring (no Docker, kubectl or Helm available). Reference manifests are in `labs/LAB26_*/files/`.

## Reference answers

1. `files/monitors.yaml` already contains the `inventory-api` ServiceMonitor and the `worker` PodMonitor. Evidence: Status, Targets shows `serviceMonitor/brewbase/inventory-api/0` and `podMonitor/brewbase/worker/0` as UP, or the `up{namespace="brewbase"}` query returning 1 for each.
2. Rule:

   ```yaml
   - alert: BrewbaseDeploymentUnavailable
     expr: kube_deployment_spec_replicas{namespace="brewbase"} > kube_deployment_status_replicas_available{namespace="brewbase"}
     for: 2m
     labels: {severity: page}
     annotations: {summary: "Deployment {{ $labels.deployment }} has fewer available replicas than desired"}
   ```

   Evidence: alert pending, then firing, then resolved after the fix.
3. Dashboard: panels `sum by (pod) (kube_pod_container_status_restarts_total{namespace="brewbase"})`, `kube_deployment_status_replicas_available` next to `kube_deployment_spec_replicas`, and `node_memory_MemAvailable_bytes`. Any valid JSON export that loads is acceptable.
4. Runbook: what it means (customer-facing capacity reduced), first commands (`kubectl -n brewbase get deploy,pods`, `kubectl -n brewbase describe deploy NAME`, `kubectl -n brewbase get events --sort-by=.lastTimestamp`, `kubectl logs --previous`), likely causes (bad image tag, failing readiness, resources, scheduling), mitigation (`kubectl rollout undo`), escalation.

## Marking notes

- Credit explaining selectors (Service labels versus Pod labels, port names), `for`, and using first-line signals in the runbook.
- Alert design depth is C25; do not penalise simple rules, but they must be symptom-oriented, have `for` and a summary.
- Common errors: ServiceMonitor selecting Pod labels; using the port number; forgetting the Prometheus selector setting; alerting on single restarts without `for`.
