# C15-L25 Node autoscaling and managing disruption: reference solution and marking notes

Not run against a cluster during authoring. `labs/LAB25_*/files/fixed.yaml` and `solution.sh` hold the reference for the lab.

## Reference answers

1. `orders-api`: PDB `maxUnavailable: 1`, `unhealthyPodEvictionPolicy: AlwaysAllow`; hostname spread `maxSkew: 1`, `ScheduleAnyway`; readiness probe and `preStop` sleep of 8 s with a 20 s grace period. `inventory-api`: 2 replicas, same spread, PDB `maxUnavailable: 1`.
2. Drain each worker with `kubectl drain NODE --ignore-daemonsets --delete-emptydir-data --timeout=180s`, wait for full availability, `kubectl uncordon NODE`. Expected loop result: failures well under 1 percent of requests (ideally 0); quote the final `loadgen ok=... fail=...` line.
3. Blocked drain: single replica with `minAvailable: 1` shows `ALLOWED DISRUPTIONS 0` and the repeating `Cannot evict pod ...` message. Fixes: more replicas with `maxUnavailable: 1` (stateless services), or for a stateful singleton a documented maintenance window or a failover replica; never delete the PDB just to get past it without a plan.
4. KWOK: 24 Running, 6 Pending with three 8-CPU nodes; one extra 8-CPU node fits all 6 (6 CPUs requested, 8 available). Cluster Autoscaler: simulates a template node of a group, finds that adding one node of that group fits the Pods, raises the group's desired size by 1 (subject to group maximum and expander); later removes the node if utilisation stays under the threshold for the delay and nothing blocks it. Karpenter: batches the 6 Pending Pods, selects the cheapest instance type(s) satisfying 6 CPUs within NodePool limits, launches directly, and later consolidates if nodes become empty or under-used, within disruption budgets.

## Marking notes

- Credit explaining why the single-replica PDB blocks (allowed disruptions 0) and fixing the design rather than deleting the PDB.
- Credit the endpoint-propagation reasoning behind `preStop` and readiness.
- The comparison must name node groups versus NodePools, scale-down threshold versus consolidation, and the blockers (PDB, unmanaged Pods, local storage, annotations).
- Common errors: draining two nodes at once; `DoNotSchedule` hostname spread leaving a replacement Pending while a node is cordoned; forgetting `uncordon`; forgetting the KWOK taint toleration.
