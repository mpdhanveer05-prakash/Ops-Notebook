# C15-L08 assignment: reference solution and marking notes

Authoring note: not run on a cluster; outcomes below are expected behaviour.

## Reference behaviour

| Task | Expected result |
|---|---|
| `release.sh`, success | Job `migrate-v8` completes; `wait` returns 0; API Deployment applied afterwards |
| `release.sh`, failing migration (`exit 1`, `backoffLimit: 0`) | Job condition `Failed` (`BackoffLimitExceeded`); `wait` times out or the script detects `failed`; logs printed; exit 1; the API Deployment is **unchanged** (compare `kubectl get deploy -o jsonpath='{.metadata.generation}'` before and after) |
| Concurrency, `Allow` | overlapping Jobs: with a 90 s job and a 60 s schedule, two Jobs active at times |
| Concurrency, `Forbid` | a due run is skipped while the previous runs; fewer Jobs than minutes; no overlap |
| Concurrency, `Replace` | the running Job is deleted when the next is due; a new Job starts each minute and none completes |
| Indexed Job with shard 3 failing | `status.completedIndexes: 0-2,4-7`, `status.failedIndexes: 3`; with `maxFailedIndexes` at 0 or default the Job fails as soon as an index exceeds its per-index limit; with enough tolerance it completes the others and ends `Failed` with reason `FailedIndexes` (the exact outcome depends on the policy; the learner explains theirs) |
| DaemonSet with `maxSurge: 1, maxUnavailable: 0` | during the rollout every node has at least one `Ready` agent pod; a node briefly has two |
| `check-batch.sh` | prints PASS lines for the four properties |

## Reference `check-batch.sh` outline

```bash
ok() { printf 'PASS %s\n' "$1"; }; bad() { printf 'FAIL %s\n' "$1"; rc=1; }
rc=0
[ "$(kubectl -n lab08 get job migrate-v8 -o jsonpath='{.status.succeeded}')" = 1 ] && ok migration || bad migration
kubectl -n lab08 get cronjob -o jsonpath='{range .items[*]}{.spec.timeZone}{" "}{.spec.concurrencyPolicy}{"\n"}{end}' | grep -qv '^ ' && ok cronjob-settings || bad cronjob-settings
nodes=$(kubectl get nodes --no-headers | wc -l)
[ "$(kubectl -n lab08 get ds node-agent -o jsonpath='{.status.numberReady}')" = "$nodes" ] && ok daemonset || bad daemonset
exit $rc
```

(Learners extend it with the age check.)

## Marking table (12 points)

| Criterion | Points |
|---|---|
| `release.sh` gates correctly; failure leaves the API untouched (evidence) | 3 |
| Concurrency experiment with three distinct behaviours and snapshots | 3 |
| Indexed Job with `backoffLimitPerIndex`, status explained | 2 |
| DaemonSet surge rollout evidence | 2 |
| `check-batch.sh` working | 1 |
| Idempotency paragraph with reasons | 1 |

## Common errors

- Giving the migration Job a fixed name and re-running `apply` (nothing happens because a completed Job is not re-run): include the version in the name or delete first.
- Using `restartPolicy: OnFailure` with `podFailurePolicy` (rejected; it needs `Never`).
- Setting `maxSurge` and a non-zero `maxUnavailable` together on a DaemonSet (not allowed to both be non-zero).
- Testing a CronJob by waiting for the schedule instead of `create job --from`.
- Forgetting the control-plane toleration and counting only workers.
