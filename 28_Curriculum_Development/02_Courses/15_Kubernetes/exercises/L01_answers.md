# C15-L01 From containers to orchestration: knowledge check answers

1. **b.** Choosing which host runs a new container (scheduling or placement) only exists when there is more than one host. Building images, writing Dockerfiles and publishing a port all work the same on a single machine.

2. **b.** `kubectl apply -f web.yaml` with `replicas: 3` states an end state and is idempotent. The others (`delete`, `exec`, `docker stop`) are imperative actions performed once.

3. A level-triggered controller reacts to the *current difference* between desired and observed state ("2 pods exist, 3 are wanted"), not to individual events. If it misses events because it was down or restarting, it simply compares again on return and acts on the gap. Nothing has to be replayed, so control-plane components can restart at any time without losing work. (An edge-triggered design would lose any event that happened during the outage.)

4. The **ReplicaSet** (created by the Deployment) controller created the new pod. At the moment of deletion the desired state was `replicas: 3` and the observed state was 2 running pods, so the controller created one more. The new name differs because pod names are generated (`<replicaset>-<random>`) and a replacement is a new object, not the old one revived.

5. **b.** In kind each node is a Docker container that runs systemd, containerd and the kubelet (and, on the control-plane node, the control-plane static pods). Pods are processes started by containerd *inside* that container.

6. A v1.34 minor stopped receiving patches on 2026-10-27, so on 2026-11-17 the cluster is **out of support** (no security fixes). Plan the upgrade now, one minor at a time (1.34 to 1.35 to 1.36 and so on; minors cannot be skipped), control plane first, then nodes, and target the newest supported minor you can validate. Credit mentioning that the current table is on the release page.

7. kubectl v1.37 against a v1.34 cluster is **not** supported: kubectl may differ from the API server by at most one minor in either direction (here the difference is three). A kubelet at v1.34 under a v1.37 API server **is** supported, because kubelets may be up to three minors older than the API server (never newer).

8. `kubectl get pods -l app=web -o wide` (for `kubectl create deployment web` the pods carry the label `app=web`; in the lab manifest the label is `app.kubernetes.io/name=web`), or `kubectl get pods -o wide` for all pods. Streaming: `kubectl get pods -w` (also `--watch`).

9. RKE1 (Rancher Kubernetes Engine v1) reached end of life on 2025-07-31 (DEP-71), so it gets no updates and Rancher 2.12 and later cannot manage it. The replacements are **RKE2** (security-focused, the successor) and **K3s** (lightweight). Plan a migration: build new clusters and move workloads, because there is no in-place conversion.

10. Reasons for: more than one host and the need for automatic recovery if a host fails; rolling updates without downtime; many services needing discovery and consistent configuration; room to grow into autoscaling. Reasons against (one small server, five customers): no multi-host problem to solve; Compose on one VM is simpler to operate and cheaper; Kubernetes adds upgrade, access-control and networking overhead that exceeds the benefit; the team's time is better spent on backups and monitoring. A good answer also states the conditions under which the decision would be revisited.
