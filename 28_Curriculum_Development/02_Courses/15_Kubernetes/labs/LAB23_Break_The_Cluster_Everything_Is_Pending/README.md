# C15-LAB23 Break the cluster: everything is Pending

> Lesson: C15-L23 Scheduling · Tier: `local-k8s` · Cost: free · About 90 minutes · Status: draft · **Broken start**

## Objective

On a four-node kind cluster with simulated zones, Brewbase stand-ins are Pending, or have no Pods at all, for five seeded reasons. Diagnose each from the scheduler's messages and events, fix it with the smallest sensible change, then spread the APIs across zones. Finish with every Deployment available and the APIs in at least two zones.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine and internet access. The scripts install `kind` and `kubectl` into `~/.local/bin` if missing. Public image: `docker.io/library/busybox:1.36`. No accounts, secrets or paid services. About 3 GB of RAM for four kind nodes.

## Prerequisites

C15-L23 read (sections 4 and 7), C15-L07 (requests), C15-L13 (PVs, optional).

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (digest in `files/lib.sh`), kubectl v1.37.0, Bash. **Status:** manifests parsed offline and scripts syntax-checked; **not run** against Docker or in CI.

## What you will build

```text
nodes: control-plane, worker (zone-a), worker2 (zone-a), worker3 (zone-b, tainted maintenance=true:NoSchedule)
brewbase:       web (2), orders-api (4), inventory-api (2), inventory-db (1 + zone-bound PV)
brewbase-batch: worker (2) under a 128Mi memory quota
```

## Steps

1. **Break it.**

   ```bash
   bash setup.sh
   ```

   Expected: cluster created, nodes labelled and tainted, manifests applied.

2. **Survey.**

   ```bash
   kubectl get nodes -L topology.kubernetes.io/zone
   kubectl get pods -A -o wide | grep -v kube-system
   kubectl get deploy -A
   ```

   Group what you see: Pods Pending, Deployments with fewer Pods than replicas, nothing at all.

3. **For each Pending Pod** run `kubectl -n brewbase describe pod NAME` and read the `FailedScheduling` event. Add up the numbers. Name the filter behind each clause (taint, selector, anti-affinity, `Insufficient cpu`, volume node affinity).

4. **For a Deployment with missing Pods** run `kubectl -n brewbase-batch describe rs` and `kubectl -n brewbase-batch describe quota`. Explain why there is no Pod to describe.

5. **Fix the five causes**, one at a time, checking after each: (a) the stale taint on `worker3`; (b) the required anti-affinity of `orders-api` (replace it with spread constraints); (c) the absurd CPU request of `inventory-api`; (d) the `nodeSelector` of `inventory-db` that contradicts its volume's zone; (e) the worker memory requests versus the namespace quota. Prefer editing manifests and re-applying over ad-hoc `kubectl edit`.

6. **Spread the APIs.** Give `orders-api` and `inventory-api` a hard zone `topologySpreadConstraint` (`maxSkew: 1`). `orders-api` also gets a soft hostname constraint.

7. **Check.**

   ```bash
   bash check.sh
   ```

   Expected: `PASS` for each of the five Deployments, zone counts and constraints, and no Pending Pods; `RESULT: all checks passed`. `bash solution.sh` applies the reference fix (`files/fixed.yaml`).

## Validation

`check.sh` requires every Deployment to have all replicas available (it retries for up to a minute), both APIs to run in at least two zones (it maps Pod nodes to zone labels), both APIs to carry a `topology.kubernetes.io/zone` spread constraint, and no Pod anywhere to be Pending. It prints `PASS`/`FAIL` lines and exits non-zero on any failure, including right after `setup.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `inventory-db` still Pending after the taint is gone | `nodeSelector` zone-a conflicts with the PV in zone-b | Remove the selector; the PV pins the Pod to `worker3` |
| `orders-api` has 3 of 4 Pods | Required anti-affinity still in place | Remove it; add spread |
| `worker` has 1 of 2 Pods and no Pending Pod | Quota exhausted | Lower the request to 50Mi (or raise the quota with a reason) |
| New Pods bunch up on one node | No spread yet | Add constraints and roll out |
| Pods from the fix wait for a rolling update | The old ReplicaSet still holds quota | Use `Recreate` for the quota-bound worker (already set) |

## Cleanup

```bash
bash cleanup.sh
```

Deletes the kind cluster (the hostPath data lives inside the node containers).

## Stretch goals

- Add a `batch` PriorityClass and a `critical` one, and watch preemption with requests sized to fill `worker`.
- Taint `worker2` with `NoExecute` and watch evictions; tolerate it for 60 seconds with `tolerationSeconds`.
- Use `kubectl describe node` to compute each node's allocated CPU requests and explain the numbers.
