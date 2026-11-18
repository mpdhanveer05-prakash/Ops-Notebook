# C15-L08 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: release.sh</summary>

```bash
set -euo pipefail
kubectl apply -f migrate-v8.yaml
if ! kubectl -n lab08 wait --for=condition=complete job/migrate-v8 --timeout=120s; then
  kubectl -n lab08 logs job/migrate-v8 || true
  exit 1
fi
kubectl apply -f api.yaml
```
A migration that exits 1 will retry until `backoffLimit`; use `backoffLimit: 0` or `kubectl wait --for=condition=failed` in a second wait to fail quickly.
</details>

<details>
<summary>Hint 2: the three concurrency policies</summary>

Use `schedule: "* * * * *"` and a job that sleeps 90 s. With `Allow` you will see two Jobs active at once; with `Forbid` every other minute is skipped (no new Job appears); with `Replace` the old Job is deleted and a new one starts each minute. Take `kubectl get jobs` and `kubectl get cronjob` snapshots every 30 s and keep timestamps.
</details>

<details>
<summary>Hint 3: indexed Job with a permanent failure</summary>

Command: `if [ "$JOB_COMPLETION_INDEX" = "3" ]; then exit 1; fi; echo shard $JOB_COMPLETION_INDEX done`. Set `backoffLimitPerIndex: 1` and `maxFailedIndexes` so that the Job keeps going. Read `status.completedIndexes` and `status.failedIndexes`, and the final condition.
</details>

<details>
<summary>Hint 4: a DaemonSet with surge</summary>

`updateStrategy.rollingUpdate: {maxSurge: 1, maxUnavailable: 0}` needs `maxUnavailable` to be 0 and the pod to tolerate two copies on one node for a moment (no host port). Watch `kubectl get pods -o wide -w` in one terminal and sample `kubectl get ds` every second in another.
</details>

<details>
<summary>Hint 5: check-batch.sh</summary>

Use `kubectl get job migrate-v8 -o jsonpath='{.status.succeeded}'`, `kubectl get cronjob -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.timeZone}{" "}{.spec.concurrencyPolicy}{"\n"}{end}'`, and compare `desiredNumberScheduled` with `kubectl get nodes --no-headers | wc -l`. For the age check list pods with `kubectl get pods -o jsonpath` on `creationTimestamp` and compare with `date -u`.
</details>
