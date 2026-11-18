# C15-L07 lab and assignment hints

Open one hint at a time, only after a real attempt. They name families of fault and places to look; they do not name the faults.

<details>
<summary>Hint 1: how to start</summary>

Do not change anything yet. Run `kubectl -n lab07 get pods -o wide` and write down every pod that is not `Running` and `READY n/n`, and every pod with a non-zero restart count. Also note which Deployments have **no pods at all**. Open `kubectl -n lab07 get events --sort-by=.metadata.creationTimestamp` in a second terminal.
</details>

<details>
<summary>Hint 2: a pod that restarts</summary>

`kubectl -n lab07 describe pod <name>`: look at `Last State`, `Reason`, `Exit Code`, the probe lines (`Liveness`, `Readiness`, `Startup`) and the Events. Two pods restart for different reasons; compare how long each lives before the kill and which event comes just before `Killing`.
</details>

<details>
<summary>Hint 3: check the probe by hand</summary>

`kubectl -n lab07 exec <pod> -- wget -qO- localhost:<port>/healthz` for each port you can think of. Compare the probe's port with the container's `ports` and with the port the process really listens on. Then measure how long the slow service takes to answer for the first time (`kubectl logs`, or watch `READY` with `-w`) and compare it with the probe window (`periodSeconds x failureThreshold`).
</details>

<details>
<summary>Hint 4: the restart that starts later</summary>

When one pod stops restarting for a reason, another reason may appear after about twenty seconds with exit code 137 and `Reason: OOMKilled`. Look at the container's environment (`kubectl -n lab07 exec <pod> -- env`) and at the ConfigMap it comes from, then at the memory limit. Remember that environment variables only change when the container is recreated.
</details>

<details>
<summary>Hint 5: the Deployment with no pods</summary>

If `kubectl get deploy` shows `0/1` and `kubectl get pods` shows nothing for it, the failure happens before a pod exists. Read `kubectl -n lab07 describe rs` (events at the bottom) and `kubectl -n lab07 describe resourcequota`.
</details>

<details>
<summary>Hint 6: sensible requests and limits</summary>

Watch real usage for a minute (`kubectl top` needs metrics-server; without it use `kubectl exec <pod> -- cat /sys/fs/cgroup/memory.current`). Set the memory request near typical usage and the limit with headroom; keep CPU requests small for these stand-ins. Check `kubectl get pod <name> -o jsonpath='{.status.qosClass}'` after the change.
</details>
