# C15-LAB08: Migrations, reports and node agents

> Tier: `local-k8s` · Cost: free · Time: about 60 to 75 minutes · Lesson: [C15-L08](../../lessons/L08_Jobs_CronJobs_And_Daemonsets.md)
> **Status:** draft; scripts not run end to end (authored without Docker).

## Objective

Run a Brewbase schema migration as a **Job** that must finish before the API is deployed, add a nightly **CronJob** in a fixed time zone that writes a report and trigger it by hand, deploy a **DaemonSet** node agent on every node including the control plane, and try a parallel indexed Job and a Job with a `podFailurePolicy`.

## Environment and cost

Ubuntu 24.04, Docker, 6 GB free RAM (three kind nodes), internet. Free.

## Prerequisites

C15-L07 and C15-L08. The migration and report are busybox shell stand-ins that print what the real jobs would do.

## Tools and versions

kind v0.33.0, Kubernetes v1.37.0, kubectl v1.37.0, `busybox:1.37.0`, `nginx:1.30.6-alpine`. CronJob `timeZone` is stable since 1.27; `podFailurePolicy` since 1.31; native sidecars are not used here.

## What you will build

```text
namespace lab08
  Job migrate (1 completion)  -> then -> Deployment orders-api (2)
  CronJob stock-report  schedule "0 2 * * *"  timeZone Asia/Kolkata  Forbid
  DaemonSet node-agent  (one pod on each of 3 nodes, tolerates the control-plane taint)
  Job indexed (6 shards, 3 parallel)      Job flaky (exit 42 -> FailJob)
```

## Steps

`bash setup.sh` creates the cluster, the namespace and copies the manifests to `~/c15-lab08`.

1. **Migration first.** Apply the Job and wait for completion, then deploy the API:

   ```bash
   kubectl apply -f ~/c15-lab08/migrate-job.yaml
   kubectl -n lab08 wait --for=condition=complete job/migrate --timeout=180s
   kubectl -n lab08 logs job/migrate
   kubectl apply -f ~/c15-lab08/api.yaml
   ```

   Kubernetes does not order a Job before a Deployment by itself. Your deploy script (or, later, a Helm hook or an Argo CD sync wave) must.
2. **Read the Job object.** `kubectl -n lab08 get job migrate -o yaml`: find `completions`, `backoffLimit`, `activeDeadlineSeconds`, `status.succeeded`, `status.completionTime`. Re-apply the file: what happens? (A completed Job is not re-run; its pod template is immutable.)
3. **The CronJob.**

   ```bash
   kubectl apply -f ~/c15-lab08/stock-report-cronjob.yaml
   kubectl -n lab08 get cronjob stock-report
   kubectl -n lab08 create job stock-report-manual --from=cronjob/stock-report
   kubectl -n lab08 wait --for=condition=complete job/stock-report-manual --timeout=120s
   kubectl -n lab08 logs job/stock-report-manual
   ```

   Expected: `STOCK REPORT generated 2026-...Z` and a stock line. Work out when the next scheduled run happens in UTC for `0 2 * * *` in `Asia/Kolkata` (UTC+05:30, no daylight saving time): 20:30 UTC the previous day.
4. **The node agent.**

   ```bash
   kubectl apply -f ~/c15-lab08/node-agent-daemonset.yaml
   kubectl -n lab08 rollout status ds/node-agent
   kubectl -n lab08 get pods -l app.kubernetes.io/name=node-agent -o wide
   ```

   One pod per node: three. Remove the `tolerations` block, apply, and see the control-plane pod go away; restore it.
5. **Parallel and failing Jobs.**

   ```bash
   kubectl apply -f ~/c15-lab08/indexed-job.yaml -f ~/c15-lab08/flaky-job.yaml
   kubectl -n lab08 get pods -l job-name=indexed -w
   kubectl -n lab08 logs -l job-name=indexed --prefix --tail=1
   kubectl -n lab08 describe job flaky | grep -A3 -i condition
   ```

   The indexed Job runs three pods at a time until six shards are done. The flaky Job fails at once with reason `PodFailurePolicy` after a single pod instead of retrying six times.
6. **Suspend.** `kubectl -n lab08 patch cronjob stock-report -p '{"spec":{"suspend":true}}'` and back to `false`.

## Validation

```bash
bash check.sh
```

Checks: `migrate` succeeded once with a single pod and `orders-api` was created after its completion; `orders-api` ready; the CronJob has `timeZone: Asia/Kolkata` and `Forbid`; a manual Job from the CronJob logged `STOCK REPORT`; the DaemonSet has one ready pod per node including the control plane; `indexed` finished 6 of 6 in Indexed mode; `flaky` failed by `PodFailurePolicy` with one pod.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `job.batch "migrate" is invalid: spec.template ... field is immutable` | changed a Job's pod template | delete the Job and recreate it |
| `wait` times out on the Job | pod `Pending` or image pull problem | `kubectl describe pod -l job-name=migrate` |
| DaemonSet shows 2 of 3 pods | no toleration for the control-plane taint | add the toleration |
| `create job --from` says the CronJob is not found | wrong namespace | `-n lab08` |
| CronJob never fires | the schedule is nightly; use the manual trigger | as in step 3 |

## Cleanup

```bash
bash cleanup.sh            # deletes the cluster and ~/c15-lab08
bash cleanup.sh --cleaned
```

## Stretch goals

- Add `ttlSecondsAfterFinished` to the migration Job and observe garbage collection.
- Change the CronJob to `concurrencyPolicy: Replace` with a long-running job and compare the behaviour of Allow, Forbid and Replace.
- Add a `successPolicy` to the indexed Job (finish when shards 0 to 2 succeed) after reading the Job documentation for your Kubernetes version.
- Change the DaemonSet image and watch the RollingUpdate with `maxUnavailable: 1`; set `maxSurge: 1, maxUnavailable: 0` and compare.

## Honest status

Authored without Docker. Verified offline: all manifests parse and validate against the Kubernetes 1.37 schemas; scripts pass `bash -n`. Not run: Job gating, CronJob manual runs, DaemonSet placement and the `podFailurePolicy` outcome.
