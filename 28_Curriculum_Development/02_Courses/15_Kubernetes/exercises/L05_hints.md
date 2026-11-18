# C15-L05 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: the numbers for your notes</summary>

For `replicas: 4`, `maxSurge: 1`, `maxUnavailable: 0`: maximum pods 5, minimum available 4. For `maxSurge: 25%` of 4: surge ceil(1) = 1, unavailable floor(1) = 1. Always write both, plus how long one step takes (readiness delay plus `minReadySeconds`).
</details>

<details>
<summary>Hint 2: sampling ReplicaSet counts</summary>

`while true; do date +%T; kubectl -n lab05 get rs -l app.kubernetes.io/name=orders-api --no-headers; sleep 1; done | tee rs-samples.txt` in a spare terminal, started before the `set image`.
</details>

<details>
<summary>Hint 3: a bad version that starts but is never ready</summary>

Set the readiness probe `httpGet.path` to `/does-not-exist` on the new template. NGINX answers 404, so the container runs (`Running`) but `READY 0/1`. Compare with the missing-image case, which shows `ErrImagePull` or `ImagePullBackOff` in `STATUS`. In both cases the old pods keep serving.
</details>

<details>
<summary>Hint 4: rollback.sh</summary>

```bash
kubectl -n lab05 rollout status deploy/orders-api --timeout=90s || {
  kubectl -n lab05 rollout undo deploy/orders-api
  kubectl -n lab05 annotate deploy/orders-api kubernetes.io/change-cause="rollback after failed rollout $(date +%F)" --overwrite
  exit 1
}
```
Remember that `rollout status` exits non-zero both on timeout and on an exceeded progress deadline.
</details>

<details>
<summary>Hint 5: measuring Recreate</summary>

Run the request loop against `inventory-api`'s Service, change the image, and count the `FAIL` lines between the first and last failure. The gap is about the time to terminate the old pods plus the time for the first new pod to become ready. Compare the numbers with `RollingUpdate`.
</details>
