# C15-L02 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: building the trace</summary>

Run `kubectl apply -f web.yaml -v=6` for the first rows, `kubectl get rs` and `kubectl get pods -o wide` for the controller rows, `kubectl describe pod` for the `Scheduled`, `Pulled`, `Created`, `Started` events (each names its source component), and `docker exec <node> crictl ps` for the runtime row. Aim for one row per object or component.
</details>

<details>
<summary>Hint 2: controlled faults, one at a time</summary>

Do one fault, record the evidence, restore, confirm everything is healthy, then do the next. For the scheduler and the controller manager, move the file out of `/etc/kubernetes/manifests` and back. For the kubelet, `docker exec c15-lab02-worker systemctl stop kubelet` and later `systemctl start kubelet`.
</details>

<details>
<summary>Hint 3: what to look for with the controller manager stopped</summary>

Scale `web` up and look at `kubectl get rs` and `kubectl get pods`. Which objects change? Which do not? Compare with the scheduler outage. The difference tells you where the baton stopped.
</details>

<details>
<summary>Hint 4: the kubelet fault</summary>

The node turns `NotReady` only after the node controller's grace period (under a minute). Existing pods on it become `Unknown` or are evicted later (default toleration five minutes). Use `kubectl describe node` to see the conditions and `kubectl get pods -o wide -w` to watch.
</details>

<details>
<summary>Hint 5: choosing the extra faults</summary>

Good extra rows: an image name that does not exist (`ErrImagePull`, `ImagePullBackOff`: kubelet and registry), a pod requesting more CPU than any node has (`FailedScheduling`: scheduler), a taint on all workers without a toleration (`FailedScheduling`). For each, name the component that produced the symptom, not only the pod state.
</details>
