# C15-LAB25 Drain without downtime and simulate node scaling

> Lesson: C15-L25 Node autoscaling and managing disruption · Tier: `local-k8s` · Cost: free · About 90 minutes · Status: draft · Automation: partial

## Objective

Make Brewbase survive node maintenance: add PodDisruptionBudgets and spread constraints, drain each worker in turn while a request loop counts failures, find the single-replica PDB that blocks a drain and fix its design. Then use KWOK fake nodes to watch the scheduler place and fail to place Pods and work out what a node autoscaler would add.

## Environment and cost

Ubuntu 24.04 with Docker Engine and internet access. About 3 GB RAM for four kind nodes. Public images only (`busybox:1.36`, `registry.k8s.io/pause:3.10`). No accounts, secrets or paid services.

## Prerequisites

C15-L25 read (sections 4 and 7), C15-L23, C15-L24.

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (digest in `files/lib.sh`), kubectl v1.37.0, KWOK v0.8.0. **Status:** manifests parsed offline, scripts syntax-checked; **not run** against Docker or in CI.

## What you will build

```text
nodes: control-plane (runs the loadgen Pod, never drained), worker, worker2, worker3
brewbase: orders-api (3), inventory-api (1 -> 2), PDBs, loadgen (counts ok and fail)
kwok-demo: 3 fake 8-CPU nodes (then a 4th) and 30 one-CPU Pods
```

## Steps

1. **Start.** `bash setup.sh`. Watch the loop: `kubectl -n brewbase logs -f pod/loadgen`.
2. **Provoke the block.** `kubectl drain c15-lab25-worker --ignore-daemonsets --delete-emptydir-data --timeout=60s`. If `inventory-api` is on that node the drain repeats `Cannot evict pod as it would violate the pod's disruption budget` and times out; if not, drain the node that hosts it (`kubectl -n brewbase get pods -o wide`). Run `kubectl -n brewbase get pdb` and explain `ALLOWED DISRUPTIONS`. Uncordon the node.
3. **Fix the design.** Write a PDB for `orders-api` (`maxUnavailable: 1`, `unhealthyPodEvictionPolicy: AlwaysAllow`), a hostname spread constraint (`ScheduleAnyway`) for both APIs, run `inventory-api` with 2 replicas and give it a PDB that allows one disruption. (A `DoNotSchedule` hostname constraint can leave a replacement Pending while a node is cordoned, because the cordoned node still counts as a domain.)
4. **Drain all workers in turn** with the loop running; wait for readiness between drains; uncordon each. Read the loop's last line (`ok=... fail=...`).
5. **KWOK.** `kubectl apply -f files/kwok-demo.yaml`. Count Running and Pending Pods in `kwok-demo` (3 nodes x 8 CPUs = 24 Pods of 1 CPU; 6 Pending). Add one more fake node (`files/kwok-node-3.yaml`) and watch the Pending Pods run. Write down what Cluster Autoscaler and Karpenter would each decide.
6. **Check.** `bash check.sh`. `bash solution.sh` performs steps 3 to 5.

## Validation

`check.sh` verifies the `orders-api` PDB, that `inventory-api` has at least 2 replicas with a PDB allowing at least one disruption, the hostname spread constraint, no cordoned nodes, a failure ratio under 1 percent in the loop's last line, four KWOK nodes and all 30 burst Pods Running. It prints `PASS`/`FAIL` and exits non-zero on failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Drain never finishes | PDB with zero allowed disruptions | Fix replicas or PDB; check `kubectl get pdb` |
| A replacement Pod stays Pending during a drain | `DoNotSchedule` hostname spread with a cordoned node | Use `ScheduleAnyway` |
| Failures during a drain | No readiness, `preStop` or single replica | Keep the readiness probe and `preStop` sleep; 2+ replicas |
| KWOK Pods Pending | Missing toleration or selector | Check `kwok-demo.yaml` |
| KWOK controller not ready | Install failed | `kubectl -n kube-system logs deploy/kwok-controller` |

## Cleanup

`bash cleanup.sh` deletes the cluster.

## Stretch goals

- Build the Karpenter KWOK provider (or the Cluster Autoscaler `kwok` provider) from the project's repository, point it at the cluster and compare its node decisions with your hand arithmetic.
- Add placeholder Pods with a negative-priority class and show them being preempted by a burst.
- Set `shutdownGracePeriod` on a kind node's kubelet and observe a node shutdown.
