# C15-L24 Autoscaling pods: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the HPA behaviour block</summary>

`scaleUp.policies: [{type: Pods, value: 4, periodSeconds: 30}]`, `scaleDown.stabilizationWindowSeconds: 180` and `scaleDown.policies: [{type: Pods, value: 1, periodSeconds: 60}]`. Remember `minReplicas: 2`. Record a line every 15 seconds with `kubectl -n brewbase get hpa orders-api -w | while read l; do echo "$(date +%T) $l"; done`.
</details>

<details>
<summary>Hint 2: no load effect</summary>

Check `kubectl top pods`: is CPU above the target? Start more load Pods. If the HPA shows `<unknown>`, check requests and metrics-server first.
</details>

<details>
<summary>Hint 3: reading the VPA</summary>

`kubectl describe vpa inventory-api` after a few minutes. Propose requests near Target, memory with headroom toward Upper Bound, and say whether the current 300m and 256Mi were reasonable. State that you did not enable an updating mode and why.
</details>

<details>
<summary>Hint 4: KEDA timings</summary>

`pollingInterval` controls how often KEDA checks, `cooldownPeriod` how long it waits before going to zero, and the HPA `behavior` controls the 1 to N steps. Use `kubectl -n brewbase get deploy worker -w` and `mq_publish 30` / `mq_purge` from `files/mq.sh`.
</details>
