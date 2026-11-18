# C15-L01 assignment: reference solution and marking notes

The lab's `solution.sh` produces a cluster and workload equivalent to this assignment with three nodes; the assignment asks for four. Authoring note: written without Docker; commands and outputs below are expected, not captured.

## Reference files

`kind-config.yaml` (abridged): name `c15-assign01`; a top-level `kubeadmConfigPatches` entry

```yaml
kubeadmConfigPatches:
  - |
    kind: KubeletConfiguration
    apiVersion: kubelet.config.k8s.io/v1beta1
    maxPods: 80
```

and nodes: one `control-plane` (with `extraPortMappings` `containerPort: 30081`, `hostPort: 18081`) and three `worker`, all with the pinned `image`.

`web.yaml`: Deployment `web` with `replicas: 4`, `nginx:1.30.6-alpine`, a `readinessProbe` (`httpGet` `/` port 80) and pod label `app.kubernetes.io/name: web`; Service `web` of `type: NodePort`, `nodePort: 30081`, with the same label as selector.

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| Cluster has 4 Ready nodes and the right name | `kubectl get nodes` | 2 |
| `web` shows 4/4 and curl on the host port returns 200 | `kubectl get deploy web`; `curl -I` | 2 |
| Kubelet patch visible | `status.capacity.pods` equals the patched value on all nodes | 1 |
| Three experiments, each with a measured interval and the responsible controller named | `disruptions.md` | 3 |
| Note covers four problems with components, a dated version check and a reasoned recommendation | `cluster-note.md` | 2 |

## Expected experiment findings

- **Delete a pod:** the gap is a few seconds (until the replacement is Running). Responsible: the ReplicaSet controller (inside kube-controller-manager); the scheduler picked the node and the kubelet started the container.
- **Scale to 0 and back to 4:** `replicas: 0` removes all pods (desired 0); scaling to 4 creates four new ones. The Deployment controller changes the ReplicaSet's replica count and the ReplicaSet controller creates the pods.
- **Stop a worker:** the node becomes `NotReady` after under a minute (the node controller grace period); pods are evicted after the toleration (300 s by default, 15 s with the lab manifest) and replaced on other nodes. With the default toleration the total gap is about five to six minutes; a learner who records seconds probably used the short toleration and should say so.

## Common errors

- The Service selector matches the wrong labels, so `curl` fails and `kubectl get endpointslices` shows no endpoints.
- `hostPort` and NodePort mismatch: the mapping targets `containerPort`, which must equal the NodePort.
- Claiming Kubernetes "restarts" pods: a pod owned by a ReplicaSet is replaced, not restarted, when it is deleted.
- Quoting a support window from memory instead of the release page.

A model recommendation for a company with one small server: do not adopt Kubernetes yet; use Compose on one VM; revisit when there are several hosts or a need for zero-downtime rollouts and automatic recovery.
