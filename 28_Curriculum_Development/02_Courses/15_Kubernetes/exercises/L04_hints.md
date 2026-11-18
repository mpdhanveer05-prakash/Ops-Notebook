# C15-L04 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: start from the lab manifest</summary>

Copy `labs/LAB04_Pods_With_Helpers/files/orders-api.yaml`, rename everything to `inventory-api`, change the port to 5000 and the Service port to 5000. Keep the `trap` pattern: run the server in the background, remember its PID, `trap ... TERM`, then `wait`.
</details>

<details>
<summary>Hint 2: the timeout in the init container</summary>

Use a counter: `i=0; until nc -z db 5432; do i=$((i+1)); [ $i -gt 30 ] && { echo "db not reachable after 60s"; exit 1; }; sleep 2; done`. A failing init container shows as `Init:Error`, then `Init:CrashLoopBackOff`.
</details>

<details>
<summary>Hint 3: the grace-period calculation</summary>

Write: propagation delay (about 3 to 5 s) as the preStop sleep, plus drain time of the application (how long your slowest request takes), plus a safety margin. For example 5 + 10 + 10 = 25 s, so a grace period of 30 s.
</details>

<details>
<summary>Hint 4: the three faults</summary>

Wrong Service name: `Init:0/2` forever, `logs -c wait-for-db` repeats "waiting"; fix the name. Init exits 1: `Init:Error`; `logs --previous -c`. Ignoring SIGTERM: remove the `trap` and use a plain `sleep infinity` as PID 1; delete the pod and time how long `Terminating` lasts (about the grace period).
</details>

<details>
<summary>Hint 5: evidence for the acceptance criteria</summary>

`kubectl -n lab04 get pod <name> -o yaml | grep -n -B2 -A4 'restartPolicy: Always'` shows the sidecar; `kubectl -n lab04 get pod pausebox -o jsonpath='{.spec.ephemeralContainers[*].name}'` shows the debug container.
</details>
