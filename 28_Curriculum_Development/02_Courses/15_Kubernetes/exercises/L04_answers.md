# C15-L04 Pods: knowledge check answers

1. **b.** Containers in a pod share the network namespace (one IP, localhost). Filesystems are separate unless a volume is shared, the process list is separate unless `shareProcessNamespace` is set, and memory limits are per container.

2. **b.** `Init:1/3` means one of the three init containers has completed and the pod is working on the next. It is not about readiness of app containers or restarts.

3. An **init container** runs once to completion, before the app containers. A **regular sidecar** is just another entry in `containers`: it starts together with the main container (no ordering guarantee) and the pod's lifetime is tied to all containers. A **native sidecar** is an init container with `restartPolicy: Always`: it starts in order (before the app), keeps running, is restarted on failure and is stopped after the app containers. It fixes (any one): the sidecar starting after the app; Jobs never completing because the sidecar never exits; sidecars being killed before they flush at shutdown.

4. (1) `kubectl describe pod <name>`: Last State, Reason, Exit Code, and the Events. (2) `kubectl logs <name> --previous`: the output of the crashed run. (3) `kubectl get pod <name> -o yaml` (or `-o jsonpath` for `status.containerStatuses`): restart count, probes and exact configuration; also acceptable `kubectl get events --field-selector involvedObject.name=<name>`. Credit giving the exit code interpretation.

5. The container used more memory than its limit; the kernel's out-of-memory killer sent SIGKILL (exit 137 = 128 + 9), and the kubelet recorded `OOMKilled`. Next: check the container's memory limit and request in the spec, the application's memory behaviour (leak or normal peak), and then raise the limit or fix the leak (C15-L07).

6. `kubectl debug -it api-1 --image=busybox:1.37.0 --target=app -c debugger --profile=general` for an interactive shell; non-interactively use `kubectl debug api-1 --image=busybox:1.37.0 --target=app -c debugger -- sh -c 'ps'` and read it with `kubectl logs api-1 -c debugger`.

7. On delete, endpoint removal and container shutdown start at the same time. Some nodes still route to the pod for a moment after the app has begun exiting, so a few requests get refused or reset (502 from a proxy). Fixes: a `preStop` hook that sleeps a few seconds so the pod keeps serving while removal propagates; graceful shutdown in the app (stop accepting, finish in-flight work, exit 0); and a grace period that covers both. Also acceptable: readiness-based draining by the load balancer, or retries on the client.

8. The grace period budget (30 s) includes the `preStop` time. The hook uses 25 s, leaving 5 s after SIGTERM, but the app needs 10 s, so the kubelet sends SIGKILL at 30 s and in-flight requests are cut. Fix: reduce the sleep (a few seconds is usually enough) and/or raise `terminationGracePeriodSeconds` above sleep plus drain time, for example 40 or 45 s.

9. **b.** Exponential back-off (about 10 s, 20 s, 40 s, and so on) capped at five minutes, reset after the container runs well for ten minutes.

10. A tag such as `latest` is mutable: different nodes may have pulled the image at different times, so they hold different content. `imagePullPolicy: Always` makes each start pull the current tag, but a tag moving between two pulls still gives different pods different content. The fix is an immutable reference: a specific version tag that your registry policy never overwrites, or a digest (`nginx@sha256:...`).
