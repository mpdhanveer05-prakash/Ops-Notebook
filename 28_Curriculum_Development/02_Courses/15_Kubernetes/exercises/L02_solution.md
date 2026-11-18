# C15-L02 assignment: reference solution and marking notes

Authoring note: written without Docker; the outputs described are what the architecture predicts and were not observed here.

## Reference failure map (the six minimum rows)

| Fault injected | Symptom | Pod state | Component at fault | First command | Evidence | What kept working |
|---|---|---|---|---|---|---|
| Scheduler manifest moved away | New pods never placed | `Pending`, NODE `<none>`, no events | kube-scheduler | `kubectl -n kube-system get pods -l component=kube-scheduler` | no scheduler pod; `describe pod` Events `<none>` | existing pods and Services |
| Controller manager manifest moved away | Scaling creates no pods | none created; ReplicaSet `CURRENT` unchanged | kube-controller-manager | `kubectl get rs`; `kubectl -n kube-system get pods` | `DESIRED 4, CURRENT 2` and no new pods | existing pods; scheduling of pods that already exist |
| `systemctl stop kubelet` on the worker | Node `NotReady`; pods on it Unknown, later evicted | `Running` then `Unknown`/replaced | kubelet | `kubectl describe node c15-lab02-worker` | condition `Ready Unknown`, message "Kubelet stopped posting node status" | containers keep running on the node until evicted |
| Image `nginx:no-such-tag` | `ErrImagePull`, `ImagePullBackOff` | `ContainerCreating` or `ErrImagePull` | kubelet pulling through containerd | `kubectl describe pod` | event "Failed to pull image ... not found" | the old ReplicaSet's pods |
| Request `cpu: "64"` | `FailedScheduling` | `Pending` | kube-scheduler (no node fits) | `kubectl describe pod` | "0/2 nodes are available: Insufficient cpu" | everything else |
| Taint every worker `NoSchedule` without toleration | `FailedScheduling` | `Pending` | kube-scheduler (taint filter) | `kubectl describe pod` | "had untolerated taint" | running pods (NoSchedule does not evict) |

Restore commands: move the manifest back; `systemctl start kubelet`; fix the image name; remove the resource request; `kubectl taint nodes --all key- ` (use the exact key with a trailing minus).

## Marking table (12 points)

| Criterion | Points |
|---|---|
| `trace.md` with at least ten steps, each naming component, object and a proving command | 3 |
| `failure-map.md` six rows, each with pasted evidence from the cluster | 3 |
| Restore commands work and the cluster ends healthy (`bash check.sh` passes) | 2 |
| Each row states what kept working | 1 |
| etcd section: one real key read, quorum rule for 3 and 5 (quorum 2 and 3; tolerates 1 and 2), backup scope (etcd snapshot, plus the PKI directory) | 2 |
| Names all eight components correctly | 1 |

## Common errors

- Describing "pod Pending" without distinguishing events from no events.
- Restarting the node or deleting the mirror pod instead of moving the manifest.
- Claiming that existing pods stop serving when the scheduler or controller manager is down.
- Reading etcd values (binary) and concluding "it is encrypted": keys only, or use the API.
