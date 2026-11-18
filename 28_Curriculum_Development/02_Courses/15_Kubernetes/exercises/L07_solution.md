# C15-L07 broken-cluster lab and assignment: reference solution and marking notes

**Spoilers.** This file names the four faults of C15-LAB07. Authoring note: written without Docker; the behaviour described is what the design predicts and was not observed on a cluster.

## The four faults

| # | Family | Where | Mechanism | Evidence that proves it |
|---|---|---|---|---|
| 1 | Probe (wrong port) | `orders-api` liveness probe port 3001 (the app listens on 3000) | the kubelet's probe is refused, so after 2 failures at 5 s intervals it kills a healthy container about every 15 s | events `Liveness probe failed: ... connection refused` then `Killing`; `wget localhost:3000/healthz` works inside the pod |
| 2 | Probe (start-up window) | `inventory-api` startup probe: `periodSeconds: 5`, `failureThreshold: 3` (15 s window) while the service takes about 25 s to start | the container is killed before it ever becomes ready, forever | events `Startup probe failed`; `kubectl logs --previous` shows the sleep before the server starts |
| 3 | Resources / configuration | ConfigMap `orders-config` has `ORDERS_MEMORY_LEAK: "1"` and the container has a 64Mi memory limit | after about 20 s the process allocates without bound and the kernel kills the container | `Last State: Terminated, Reason: OOMKilled, Exit Code: 137`; `env` shows the variable; visible only after fault 1 is fixed because the liveness kill comes first |
| 4 | Admission / quota | `ResourceQuota lab07-quota` allows 5 pods; four Deployments plus `loadgen` already use them, so the `worker` cannot create its pod | no pod object exists, so nothing is Pending | `kubectl describe rs` events `FailedCreate ... exceeded quota: lab07-quota, requested: pods=1, used: pods=5, limited: pods=5`; Deployment `worker` `0/1` |

The faults mask each other: the natural order of discovery is 1 and 2 (restart counts), then 4 (a Deployment with no pods), then 3 (OOM) once the liveness kills stop.

## Reference repair

`files/fixed.yaml` shows the finished state; `solution.sh` applies it and restarts the Deployments:

- orders-api liveness port 3000.
- inventory-api startup probe `failureThreshold: 12` (60 s window).
- ConfigMap `ORDERS_MEMORY_LEAK: "0"` (and a restart, because it is read as an environment variable).
- Quota raised to `pods: "10"`.
- Requests and limits for every container (for example orders-api and inventory-api: requests 50m/32Mi, limits 200m/128Mi; web: 20m/32Mi and 100m/64Mi; worker: 10m/16Mi and 50m/32Mi). These are justified by the stand-ins' tiny real usage, not by production values; the learner's numbers need an observation-based justification.

Fixing the quota by deleting `loadgen` is also valid, but the check needs `loadgen`, so a learner should raise the quota or recreate the pod.

## Marking table (15 points)

| Criterion | Points |
|---|---|
| All four faults found, each with evidence from `describe`, logs or events | 6 |
| One change at a time with the symptom noted after each change (timeline in `incident.md`) | 2 |
| Requests and limits on every container with reasons; QoS class stated | 2 |
| `check.sh` passes with no restarts and no failed requests in the observation window | 2 |
| Incident note: precise symptom, causes, fix, concrete prevention items with owners | 3 |

## Notes on the assignment

- The fragility experiment (probe window equal to measured start-up time) should show intermittent failures; learners report the count honestly (it may be zero on a fast machine; the lesson is the reasoning about variance).
- `lint-resources.sh` should fail on the broken namespace (no requests/limits; liveness port 3001 not a declared container port; startup window) and pass on the fixed one. Declared container ports: the stand-ins declare `containerPort` 3000 and 5000.
- In-place resize applies only to clusters at 1.35 or newer (the lab cluster is 1.37): `kubectl patch pod <name> --subresource resize --patch '{"spec":{"containers":[{"name":"orders-api","resources":{"requests":{"cpu":"100m"},"limits":{"cpu":"250m"}}}]}}'`. A CPU-only resize with the default `resizePolicy` should not restart the container. The Deployment's template is unchanged.

## Common errors

- Fixing the liveness port and stopping, then calling the OOM "random".
- Raising the memory limit to hide the leak instead of disabling the failure switch.
- Editing the ConfigMap and not restarting the pods.
- Reading `Pending` as the only sign of a blocked Deployment (a quota block leaves no pod to be Pending).
