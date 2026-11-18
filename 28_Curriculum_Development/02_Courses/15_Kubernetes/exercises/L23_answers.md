# C15-L23 Scheduling: knowledge check answers

1. **(c) requests.** The scheduler adds up the requests of Pods already bound to a node and compares the sum plus the new Pod's request with the node's allocatable resources. Limits and live usage are not used.

2. Checks: `kubectl describe node` for each node's "Allocated resources" (are requests really that high? could they be right-sized?); `kubectl describe` of the Pod for its requests; `kubectl get nodes -o custom-columns=NAME:.metadata.name,TAINTS:.spec.taints` for the taint on three nodes; whether the Pod is meant to run on those nodes at all. Fixes for the taint clause: if the Pod belongs on the `dedicated=gpu` nodes, add a toleration (`key: dedicated, operator: Equal, value: gpu, effect: NoSchedule`) plus a node affinity or selector; if it does not, it correctly stays off them and the real fixes are in the other clause (lower memory requests or more capacity). Removing the taint is wrong if the nodes are meant to be reserved.

3. Required anti-affinity on the hostname allows at most one Pod per node, so five replicas need five nodes; four schedulable nodes leave one Pod Pending forever (and fewer during maintenance). Use `topologySpreadConstraints` (hard across zones, soft across hostnames) or `preferredDuringScheduling` anti-affinity so Pods spread when they can and still schedule when they cannot.

4. Minimum is 1, so the skews are 2, 2, 0 and 1. A new Pod may go only into the zone with 1 Pod: the result is 3, 3, 2, 2 with minimum 2 and every skew at most 1. Placing it in the zone with 2 would give a zone with 3 and a minimum of 1 (skew 2), and the zones with 3 would reach skew 3, so both are refused.

5. `NoSchedule` stops new Pods without a toleration being placed but leaves running Pods alone; `NoExecute` also evicts running Pods that lack a toleration (optionally after `tolerationSeconds`). To run on the tainted node and only there, add a toleration for `dedicated=batch` with effect `NoSchedule` **and** a node affinity or `nodeSelector` (for example on a node label set on those nodes). A toleration alone does not attract the Pod.

6. The rule is evaluated only when the Pod is scheduled. If node labels change later, a running Pod that no longer satisfies the rule is not evicted.

7. Two fits: a ResourceQuota that rejects Pod creation (read ReplicaSet events: `exceeded quota`), and an admission rejection such as Pod Security or a ValidatingAdmissionPolicy (ReplicaSet `FailedCreate` with the policy message). `kubectl describe rs` (and `kubectl describe quota` for the first) distinguishes them from a scheduling problem, which would show Pending Pods with `FailedScheduling` events. Credit also a missing ServiceAccount (`serviceaccount "x" not found`) as a third cause.

8. A Pod preempts when it is unschedulable, its PriorityClass has `preemptionPolicy: PreemptLowerPriority` (the default) and evicting one or more strictly lower-priority Pods from a node would let it fit. It does not preempt equal or higher priority Pods, does not preempt when the cause is not resources (for example a taint or selector mismatch), and does not preempt with `preemptionPolicy: Never` (it only gets queue priority).

9. Find the PV: `kubectl get pvc NAME -o jsonpath='{.spec.volumeName}'`, then `kubectl get pv NAME -o jsonpath='{.spec.nodeAffinity}'` (or `describe pv`, "Node Affinity") to read the zone or node. Then change the Pod to be allowed on nodes in that zone: remove or correct a conflicting `nodeSelector`, affinity or topology constraint; a bound volume cannot be moved. For new volumes use a StorageClass with `volumeBindingMode: WaitForFirstConsumer`.
