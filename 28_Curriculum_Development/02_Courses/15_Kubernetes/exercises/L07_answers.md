# C15-L07 Health, resources and QoS: knowledge check answers

1. **c.** A failing readiness probe marks the pod not Ready; it is removed from Service endpoints but the container keeps running (no restart, no deletion). Liveness and startup failures restart containers.

2. **b.** While a startup probe is defined and has not succeeded, only it runs; liveness and readiness are disabled. Once it succeeds the other two take over. It can use any handler type and does not replace readiness.

3. The window is 5 s x 6 = 30 s, which is less than the 40 s needed, so the container is killed before it starts and loops. Choose a window with margin: for example `periodSeconds: 5`, `failureThreshold: 16` (80 s, a 100 percent margin over the measured 40 s), because start-up varies with node load and image cache. Do not solve it with a long `initialDelaySeconds` on liveness, which delays real crash detection.

4. CPU: floor(3800 / 250) = 15 pods. Memory: floor(7200 / 512) = 14 pods (14 x 512 = 7168; 15 x 512 = 7680 > 7200). Memory limits the node to **14 pods**.

5. CPU is compressible: at the limit the kernel throttles the container's CPU time (CFS quota), so it slows down but is not killed; the operator sees latency and throttling counters, not restarts. Memory is not compressible: at the limit the kernel's OOM killer kills the container (SIGKILL); the operator sees `OOMKilled`, exit code 137 and a rising restart count.

6. The liveness probe fails with "connection refused" while the application is healthy, so the probe most likely targets the wrong port (or path/interface). The kubelet kills a healthy container (exit 137 is SIGKILL from the kill, not an OOM here: check `Reason: Error`, not `OOMKilled`). Confirm by running the probe by hand (`kubectl exec <pod> -- wget -qO- localhost:<port>/healthz`) and comparing with the containerPort, then correct the probe port (and, if appropriate, add a startup probe and looser thresholds).

7. **b.** Guaranteed needs CPU and memory requests and limits in every container, with requests equal to limits. (a) has no limit so it is Burstable; (c) is Burstable (memory limit only implies request = limit for memory, but CPU is missing); (d) is BestEffort.

8. Options: (1) raise the quota (`pods`) if the namespace legitimately needs more capacity and the platform team agrees; (2) free capacity by removing or consolidating pods (scale something down, delete unused objects). Check first what uses the quota (`kubectl describe resourcequota team-quota`, `kubectl get pods`), whether the quota or the demand is wrong, and who owns the namespace budget.

9. If liveness queries the database, a database restart or failover makes every pod fail liveness; the kubelet restarts all of them at the same time; when the database returns, the restarted pods reconnect together (a thundering herd) and may overload it again, and the outage lasts longer than the database's own. Safer: liveness checks only that the process is responsive; readiness may reflect dependencies if you want traffic withdrawn; the application retries connections with back-off; alerts report the database problem.

10. ```yaml
    apiVersion: v1
    kind: LimitRange
    metadata: {name: defaults, namespace: brewbase}
    spec:
      limits:
        - type: Container
          defaultRequest: {cpu: 50m, memory: 64Mi}
          default:        {cpu: 250m, memory: 128Mi}
          max:            {cpu: "1", memory: 1Gi}
    ```
    A container created with no resources receives the default request and limit, so its pod is **Burstable** (requests below limits), no longer BestEffort. (It would be Guaranteed only if the default request equalled the default limit.)
