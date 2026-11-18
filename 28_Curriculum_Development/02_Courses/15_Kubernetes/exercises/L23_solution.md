# C15-L23 Scheduling: reference solution and marking notes

Not run against a cluster during authoring (no Docker or kubectl available). The lab's `files/fixed.yaml` is the reference for the lab itself.

## Lab marking table

| Fault | Evidence | Cause | Fix |
|---|---|---|---|
| `web` Pending | `1 node(s) had untolerated taint {maintenance: true}, 2 node(s) didn't match Pod's node affinity/selector` (plus the control-plane taint) | The only zone-b node has a leftover maintenance taint | `kubectl taint node c15-lab23-worker3 maintenance=true:NoSchedule-` (or a toleration if the maintenance is real) |
| `orders-api` 3 of 4 | `didn't match pod anti-affinity rules` | Required hostname anti-affinity with 4 replicas and 3 workers | Zone spread (hard) and hostname spread (soft) |
| `inventory-api` Pending | `Insufficient cpu` on all workers | Request of 64 CPUs | Request about 50m, based on measurement |
| `inventory-db` Pending | volume node affinity / selector mismatch | PV pinned to zone-b, Pod pinned to zone-a | Remove the Pod's zone selector; the volume decides the zone |
| `worker` 1 of 2, no Pending Pod | `exceeded quota` in `describe rs` | Second Pod would use 200Mi against 128Mi | Reduce requests to 50Mi each (or a justified quota increase) |

Marking: credit reading the event arithmetic, noticing that fault 5 creates no Pod, and fixing causes rather than disabling features (no deleting the quota, no `nodeName`). The final state needs spread constraints, not just luck.

## Assignment reference

1. `checkout`: `topologySpreadConstraints` with zone `maxSkew: 1` (`DoNotSchedule`) and hostname `maxSkew: 1`. With zone-a holding two nodes and zone-b one, five replicas end 3/2 or 2/3 across zones depending on placement order; hostname skew keeps at most two on a node when possible. Credit explaining that `maxSkew: 1` across zones alone allows 3 in zone-a (3 versus 2).
2. Taint `dedicated=batch:NoSchedule` on the zone-b node; `batch` has the toleration and a node affinity or selector; `checkout` has no toleration, so it stays off. Because zone-b then has no schedulable node for `checkout`, a zone constraint counts only eligible nodes if `nodeTaintsPolicy: Honor` is set; discuss this interaction.
3. Priority classes `brewbase-critical` (100000) and `brewbase-batch` (1000, `preemptionPolicy: Never`); events: `Preempted` for the batch Pod and `Scheduled` for the critical Pod.
4. Table rows: `Insufficient cpu` / describe node; `untolerated taint` / `get nodes -o custom-columns` taints; `didn't match Pod's node affinity/selector` / `get nodes --show-labels`; `volume node affinity conflict` / `describe pv`; `exceeded quota` / `describe quota` and ReplicaSet events.
