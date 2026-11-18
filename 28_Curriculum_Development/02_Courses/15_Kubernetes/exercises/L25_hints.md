# C15-L25 Node autoscaling and managing disruption: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: PDB choice</summary>

`maxUnavailable: 1` works for any replica count above 1 and does not need editing when you scale. Remember `unhealthyPodEvictionPolicy: AlwaysAllow`. Check `kubectl get pdb`: `ALLOWED DISRUPTIONS` must be at least 1 while all replicas are Ready.
</details>

<details>
<summary>Hint 2: a blocked drain</summary>

Single replica plus `minAvailable: 1` gives zero allowed disruptions. Fix 1: two replicas with `maxUnavailable: 1`. Fix 2 (for a stateful singleton): do not use a PDB that blocks, and plan maintenance with a failover or a short, announced outage; say why.
</details>

<details>
<summary>Hint 3: failures during a drain</summary>

Look at the endpoint timing: does the Pod have a readiness probe and a `preStop` sleep longer than the endpoint propagation delay? Did you drain two nodes at once? Were replicas on the same node?
</details>

<details>
<summary>Hint 4: KWOK arithmetic</summary>

Allocatable CPU per fake node is 8; each Pod requests 1 CPU, so a node holds 8 (and 110 Pods is not the limit here). Three nodes hold 24, so 30 - 24 = 6 Pods are Pending; one more node holds up to 8, enough for 6. Karpenter would pick instance types to fit the 6 CPUs together; Cluster Autoscaler would grow a group by the number of template nodes needed.
</details>
