# C15-L23 Scheduling: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: checkout placement</summary>

Two constraints: `topology.kubernetes.io/zone` with `maxSkew: 1` and `DoNotSchedule`, and `kubernetes.io/hostname` with `maxSkew: 1`. Work out what five replicas over zones with 2 and 1 nodes can look like. Does "no zone more than 3" hold with the zone spread? Check the placement with `kubectl get pods -o wide` and the zone labels.
</details>

<details>
<summary>Hint 2: reserving zone-b for batch</summary>

Taint the node (`dedicated=batch:NoSchedule`), give `batch` a toleration for it **and** a `nodeSelector` or node affinity for `topology.kubernetes.io/zone: zone-b` (or the node name). Check that `checkout` does not appear on that node, even though its zone constraint would like a replica there. What does that do to the spread? Explain it.
</details>

<details>
<summary>Hint 3: preemption</summary>

Fill the workers: choose requests so that batch Pods use almost all allocatable CPU (see "Allocated resources" in `kubectl describe node`). Then create a critical Pod whose request does not fit without removing a batch Pod. Look for `Preempted` events on the batch Pod and `Scheduled` on the critical one. Note that `preemptionPolicy: Never` on the batch class affects the batch Pods' own ability to preempt, not their being preempted.
</details>

<details>
<summary>Hint 4: the triage table</summary>

For each row write: the message fragment, the filter plugin behind it, the confirming command (`describe node`, `get nodes --show-labels`, `describe quota`, `describe pv`) and the fix. The five causes are resources, taint, affinity or selector, volume topology and quota.
</details>
