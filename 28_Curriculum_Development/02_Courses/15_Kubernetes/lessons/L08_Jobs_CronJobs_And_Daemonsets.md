---
id: C15-L08
course: C15
module: C15-M2
title: Jobs, CronJobs and DaemonSets
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C15-L07]
environment: local-k8s
cost: "Free. kind and kubectl on a laptop or VM; public images only."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0"]
diagrams: []
labs: [C15-LAB08]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Jobs, CronJobs and DaemonSets

## 1. Lesson introduction

Brewbase has three chores that do not fit a Deployment. When a release changes the database schema, a migration must run **once**, finish successfully, and only then may the new API versions start. Every night at 02:00 India time a report of stock levels must be generated for the regional managers, even if someone restarts a node at 01:59. And every machine in the cluster must run a small agent that collects its disk and memory figures, including machines that join next week.

A Deployment is the wrong tool for each. It keeps pods running forever, so a pod that finishes its work would be restarted again and again. It runs *N* copies somewhere, not one per node. And it has no notion of time. Kubernetes provides one workload object for each of these shapes: a **Job** runs work to completion (once, or many times in parallel), a **CronJob** creates Jobs on a schedule, and a **DaemonSet** runs one pod on every node (or every selected node).

This lesson teaches how to run one-off and parallel batch work with Jobs and their retry and failure rules, how to schedule recurring work with CronJobs without surprises about time zones and overlaps, and how to run per-node agents with DaemonSets and update them safely. In the lab you run the Brewbase schema migration as a Job that gates the API, a nightly report in a fixed time zone, and a node agent on every node including the control plane.

**The problem this lesson solves:** batch, scheduled and per-node work forced into Deployments restarts finished work, skips schedules, and misses nodes, while the right objects give you retries, history, time zones and automatic node coverage.

## 2. Prerequisites

- [C15-L07](L07_Health_Resources_And_Quality_Of_Service.md): restart behaviour, resources and quotas (jobs consume quota too).
- [C15-L04](L04_Pods_The_Unit_Of_Scheduling.md): `restartPolicy`, pod phases `Succeeded` and `Failed`; [C15-L05](L05_Deployments_ReplicaSets_And_Rolling_Updates.md): rolling update ideas, which DaemonSets reuse.
- Cron expressions: C06 covered scheduling on Linux with cron and systemd timers; the five-field syntax is repeated here.

**Self-check:**

1. Which `restartPolicy` values are allowed for a pod that is meant to finish? (`OnFailure` or `Never`.)
2. What does exit code 0 mean to a Job? (Success.)
3. In cron syntax, what does `0 2 * * *` mean? (Minute 0 of hour 2, every day of the month, every month, every day of the week: daily at 02:00.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Run one-off and parallel batch work with Jobs using `completions`, `parallelism`, `backoffLimit` and `podFailurePolicy`.
2. Schedule recurring work with CronJobs and choose `concurrencyPolicy`, `timeZone` and history limits.
3. Run one pod per node with DaemonSets and control their rollout and node coverage.

## 4. Conceptual explanation

### 4.1 Jobs: run to completion

A **Job** creates one or more pods and keeps retrying until a specified number of them have **succeeded** (exited with code 0). Then the Job is complete and its pods stay around (finished, so you can read their logs) until you delete the Job or a TTL removes it.

Pod template rules: `restartPolicy` must be `Never` or `OnFailure`. With `Never`, a failed pod is left as `Failed` and the Job controller creates a **new pod** to retry (so you can inspect the failed pod's logs). With `OnFailure`, the kubelet restarts the container in the *same* pod. A Job's pod template is **immutable** after creation: to change a Job you delete and recreate it.

The key fields:

| Field | Meaning |
|---|---|
| `completions` | how many pods must succeed (default 1) |
| `parallelism` | how many pods may run at the same time (default 1) |
| `backoffLimit` | retries allowed before the Job is marked failed (default 6); retries back off exponentially (10 s, 20 s, 40 s, ... capped at 6 minutes). `backoffLimit: 2` allows the first attempt plus two retries: the Job fails after the **third** failed pod |
| `activeDeadlineSeconds` | maximum wall-clock time for the whole Job, retries included; when exceeded, running pods are terminated and the Job fails with reason `DeadlineExceeded`. It takes precedence over `backoffLimit` |
| `ttlSecondsAfterFinished` | automatically delete a finished Job (and its pods) after this many seconds |
| `suspend` | `true` stops creating pods (and terminates running ones) without deleting the Job; set it back to `false` to continue |
| `completionMode` | `NonIndexed` (default) or `Indexed` |

**Patterns by parameters:**

- *One-off task* (migration): `completions: 1`, `parallelism: 1`.
- *Fixed work items* (process 6 shards, 3 at a time): `completions: 6`, `parallelism: 3`.
- *Indexed Job*: with `completionMode: Indexed` each pod gets a stable index from 0 to `completions - 1` in the environment variable `JOB_COMPLETION_INDEX` (and in the pod annotation and hostname). This is how you assign shard `n` to pod `n` without a queue. Retries of index `n` receive index `n` again.
- *Work queue*: `parallelism: N` and no `completions`; the pods coordinate through an external queue and exit when it is empty. The Job completes when any pod succeeds and all have terminated.

**Jobs are at-least-once.** A pod can be started twice (a node fails, a pod is evicted, a retry happens after a timeout). Design the work to be **idempotent** (running it twice is harmless): migrations that check the schema version first, reports that overwrite their output file, payments that carry an idempotency key.

### 4.2 Failure handling: backoffLimit, podFailurePolicy and successPolicy

Not all failures deserve a retry. A pod killed because its node was drained is not the application's fault; an exit code that means "invalid input" will never succeed on retry. **`podFailurePolicy`** (stable since Kubernetes 1.31; requires `restartPolicy: Never`) lets you decide per failure:

```yaml
podFailurePolicy:
  rules:
    - action: FailJob            # stop immediately, do not retry
      onExitCodes:
        containerName: main
        operator: In
        values: [42]
    - action: Ignore             # do not count against backoffLimit
      onPodConditions:
        - type: DisruptionTarget # the pod was evicted, preempted or drained
```

Actions: `FailJob` (fail the whole Job now), `Ignore` (do not count it toward `backoffLimit`; create a replacement), `Count` (count it, the default behaviour) and `FailIndex` (fail only that index of an Indexed Job, used with `backoffLimitPerIndex`). Failed Jobs show a condition `Failed` with the reason `BackoffLimitExceeded`, `DeadlineExceeded` or `PodFailurePolicy`, which tells you why.

**`successPolicy`** (stable since 1.33; Indexed Jobs only) lets a Job finish early once enough work is done, for example "succeed when indexes 0 to 2 are done" or "when any 3 indexes succeed" with `succeededIndexes` or `succeededCount`; the remaining pods are terminated. It suits workloads where the leader finishes and workers need not.

### 4.3 Job ordering: the migration gate

Brewbase's rule: *run the schema migration, and start the new API only after it succeeded*. Kubernetes does **not** order objects across kinds: if you `kubectl apply` a Job and a Deployment together, both start at once. You have to add the ordering yourself, and there are four ways:

1. **Deployment script or pipeline step:** apply the Job, `kubectl wait --for=condition=complete job/migrate`, then apply the Deployment. Simple and explicit (this is the lab).
2. **Helm hooks** (`pre-install`, `pre-upgrade`): Helm runs a hook Job and waits for it before applying the chart's other resources (C15-L19).
3. **GitOps sync waves or hooks:** Argo CD runs resources in numbered waves and has `PreSync` hooks (C15-L29); Flux orders by dependency between Kustomizations (C15-L30).
4. **Init container in the API pod** that waits for the migration, or an application that checks the schema version at start. An init container cannot see the Job without Kubernetes API access (which needs RBAC), so it usually checks the database's schema version instead.

Migrations must also be **backward compatible** with the version still running (C15-L05): add columns first, switch code, remove columns later, so the Job can run while old pods still serve.

### 4.4 CronJobs

A **CronJob** creates a Job on a repeating schedule, using the same template idea:

```yaml
apiVersion: batch/v1
kind: CronJob
metadata: {name: stock-report}
spec:
  schedule: "0 2 * * *"            # minute hour day-of-month month day-of-week
  timeZone: "Asia/Kolkata"
  concurrencyPolicy: Forbid
  startingDeadlineSeconds: 300
  successfulJobsHistoryLimit: 3
  failedJobsHistoryLimit: 1
  suspend: false
  jobTemplate:
    spec:
      backoffLimit: 1
      template:
        spec:
          restartPolicy: OnFailure
          containers: [{name: report, image: busybox:1.37.0, command: ["sh","-c","echo report"]}]
```

**Schedule syntax** has five fields: minute (0-59), hour (0-23), day of month (1-31), month (1-12), day of week (0-6, Sunday is 0). `*` means every value, `*/15` every fifteenth, `1,15` a list, `1-5` a range. Macros: `@hourly`, `@daily`, `@weekly`, `@monthly`. If both day-of-month and day-of-week are restricted, the Job runs when **either** matches (a long-standing cron rule that surprises people).

**Time zone.** Without `timeZone`, a CronJob schedule is interpreted in the time zone of the **kube-controller-manager**, usually UTC, which is a common cause of "my job ran at the wrong hour". The `timeZone` field (stable since 1.27) takes an IANA name such as `Asia/Kolkata` (UTC+05:30, no daylight saving), `Europe/Berlin`, `America/New_York`. Do not embed `CRON_TZ=` or `TZ=` inside `schedule`; it is not supported (recent versions reject it), use the field. Zones with daylight saving create two edge cases: a local time that does not exist (the spring-forward hour) and one that occurs twice (the autumn hour). For critical jobs choose a UTC schedule or a zone without DST, or test the transitions.

**Concurrency policy** decides what happens when a run is due while the previous one is still active: `Allow` (default; runs overlap), `Forbid` (skip the new run), `Replace` (stop the old Job, start the new). For reports and migrations use `Forbid`; for idempotent refreshes `Replace` can be sensible.

**Missed runs.** If the controller was down or the cluster could not start a Job at the scheduled time, `startingDeadlineSeconds` is how late a start may still be accepted; after that the run is **skipped** (counted as missed). Without a deadline the controller counts missed schedules since the last run, and if there are **more than 100**, it stops scheduling and reports an error. Set a deadline that matches how late the report is still useful.

**History and cleanup.** `successfulJobsHistoryLimit` (default 3) and `failedJobsHistoryLimit` (default 1) keep recent Jobs for logs; the pods of kept Jobs count against quotas. `ttlSecondsAfterFinished` in the `jobTemplate` removes them on a timer too.

**Suspend** (`spec.suspend: true`) stops new Jobs, leaving existing ones. Use it for maintenance windows or when a job is misbehaving. A manual run: `kubectl create job NAME --from=cronjob/stock-report`.

Like all Jobs, CronJob runs are **at-least-once** in rare cases (two Jobs for one schedule, or none): make the work idempotent. For work that must not drift, monitor "time since last successful run", not "did the Job exist".

### 4.5 DaemonSets: one pod per node

A **DaemonSet** ensures that a copy of a pod runs on **every node that matches**, and adds one automatically when a node joins, and removes it when the node leaves. Typical users:

| Use | Examples |
|---|---|
| Log collectors | Fluent Bit, Vector, Grafana Alloy |
| Node metrics | node-exporter |
| Networking | CNI agents (kindnet, Calico, Cilium), kube-proxy (in many distributions) |
| Storage | CSI node plug-ins |
| Security | runtime monitoring agents (Falco) |

You do not set `replicas`; the count follows the nodes. Placement uses the normal scheduler with a node affinity that the DaemonSet controller adds, so taints, tolerations and selectors apply.

**Which nodes?** By default all nodes that the pods *tolerate*. The DaemonSet controller automatically adds tolerations for conditions such as `not-ready`, `unreachable`, `disk-pressure` and `memory-pressure`, so agents keep running on struggling nodes. It does **not** tolerate the **control-plane taint** (`node-role.kubernetes.io/control-plane:NoSchedule`) unless you add that toleration, which is why a node agent might cover only the workers. Restrict coverage with `nodeSelector` or `affinity` (for example only GPU nodes).

**Updates.** `updateStrategy.type: RollingUpdate` (default) replaces pods node by node; `rollingUpdate.maxUnavailable` (default 1) limits how many nodes lose their agent at once, and `maxSurge` (when set, with `maxUnavailable: 0`) starts the new pod before stopping the old one, for agents that must not leave a gap. `minReadySeconds` adds a settling time. `OnDelete` updates a pod only when you delete it, for agents you must update in a controlled order.

Operational cautions: DaemonSet pods often need host access (`hostPath` volumes, `hostNetwork`, privileged mode), which the `restricted` Pod Security level blocks, so they live in a separate, more permissive namespace (C15-L21). Give critical agents a high `priorityClassName` such as `system-node-critical` so that they are not preempted (C15-L23), and set resource requests: one DaemonSet pod on each of 500 nodes is 500 times its request.

## 5. Architecture and working principles

### 5.1 Who does what

| Object | Controller | What it creates | Finished state |
|---|---|---|---|
| Job | Job controller (in kube-controller-manager) | pods (not ReplicaSets) | condition `Complete` or `Failed`; pods kept until deletion or TTL |
| CronJob | CronJob controller | Jobs, on schedule, named `<cronjob>-<scheduled time in minutes since epoch>` | keeps the last N Jobs per the history limits |
| DaemonSet | DaemonSet controller | one pod per matching node, each with a node affinity for exactly one node | never finishes; follows the node list |

A Job's pods carry the labels `job-name=<name>` and `batch.kubernetes.io/job-name`, so `kubectl get pods -l job-name=migrate` finds them, and `kubectl logs job/migrate` reads one of them. A CronJob's Jobs have an `ownerReference` to the CronJob, and so do manually triggered Jobs made with `--from=cronjob/...`, which also carry the annotation `cronjob.kubernetes.io/instantiate: manual` (the lab's check uses it).

### 5.2 What a Job's status tells you

`status.active` (running pods), `status.succeeded`, `status.failed`, `status.startTime`, `status.completionTime`, and `status.conditions` (`Complete`, `Failed`, `Suspended`, and `SuccessCriteriaMet` when a success policy fires). For Indexed Jobs `status.completedIndexes` lists finished shards as ranges like `0-2,4`. `kubectl get job` shows `COMPLETIONS 3/6` and `DURATION`. Read `kubectl describe job` for events such as `SuccessfulCreate`, `BackoffLimitExceeded` and `FailedCreate` (quota!).

### 5.3 Time in a CronJob

A CronJob evaluates `schedule` in `timeZone` (or the controller manager's zone), computes the next due instant, creates the Job, and records `status.lastScheduleTime`. For `0 2 * * *` in `Asia/Kolkata`, which is UTC+05:30 all year, the instant is 20:30 UTC on the previous calendar day (`02:00 - 05:30 = 20:30`). With a UTC-based schedule the same 02:00 India time is `30 20 * * *`. If you used the default zone (UTC) and wrote `0 2 * * *`, the job would run at 07:30 India time: a classic mistake.

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: the migration that raced the release.** A release pipeline applied the migration Job and the new Deployment in one `kubectl apply -f`. On a slow day the API pods started and queried a column that did not exist yet, returned errors for two minutes and failed readiness; on a fast day nothing went wrong. The team changed the pipeline to apply the Job, `kubectl wait --for=condition=complete`, and only then apply the Deployment, and made the migration backward compatible so that the previous version could keep serving during the run.

**Example 2: the report at the wrong hour.** The nightly stock report was meant for 02:00 India time but arrived at 07:30, because the CronJob had no `timeZone` and used UTC. Setting `timeZone: Asia/Kolkata` fixed the hour; a smoke test now checks `kubectl get cronjob -o jsonpath='{.spec.timeZone}'` in CI.

**Example 3: overlapping runs.** A reconciliation CronJob with `concurrencyPolicy: Allow` started a new run every five minutes. One day it took 12 minutes because of a slow database, and three overlapping runs competed and doubled the load. `Forbid` with an alert on "time since last success" fixed the overlap and made lateness visible.

**Example 4: the agent that skipped the control plane.** A log collector DaemonSet covered every worker node but never the control-plane nodes, so API server logs were missing during an incident. A toleration for `node-role.kubernetes.io/control-plane` added the missing pods, and a check compares `desiredNumberScheduled` with the node count.

**Example 5: do not retry what cannot succeed.** A data-import Job retried six times with back-off, for twelve minutes, on a malformed input file. With a `podFailurePolicy` mapping the importer's "invalid input" exit code to `FailJob`, it fails immediately and the alert says why.

## 7. Technical demonstration

For **Ubuntu 24.04**, kind cluster `c15-lab08` (one control-plane node and two workers), namespace `lab08`. Outputs are typical, not captured.

### 7.1 A one-off Job

```bash
kubectl apply -f migrate-job.yaml
kubectl -n lab08 get job migrate -w
kubectl -n lab08 logs job/migrate
kubectl -n lab08 get pods -l job-name=migrate
```

```text
NAME      STATUS    COMPLETIONS   DURATION   AGE
migrate   Running   0/1           3s         3s
migrate   Complete  1/1           9s         9s
migrating orders schema v7 -> v8
migration complete
NAME            READY   STATUS      RESTARTS   AGE
migrate-x7k2p   0/1     Completed   0          20s
```

The pod is `Completed` (phase `Succeeded`) and stays so you can read its logs. Re-applying the same file does nothing; to run the migration again you must delete the Job (and the next release should create a new Job name, for example including the version).

### 7.2 Gate the API on the migration

```bash
kubectl apply -f migrate-job.yaml
kubectl -n lab08 wait --for=condition=complete job/migrate --timeout=180s
kubectl apply -f api.yaml
```

```text
job.batch/migrate condition met
deployment.apps/orders-api created
```

If the migration failed, `wait` would time out (or the Job would show `Failed`), the pipeline stops, and the API is not deployed. `kubectl wait --for=condition=failed job/migrate` can detect the failure sooner.

### 7.3 Parallel indexed work and a failure policy

```bash
kubectl apply -f indexed-job.yaml -f flaky-job.yaml
kubectl -n lab08 get pods -l job-name=indexed
kubectl -n lab08 logs -l job-name=indexed --prefix --tail=1
kubectl -n lab08 get job flaky -o jsonpath='{.status.conditions[*].type}{" "}{.status.conditions[*].reason}{"\n"}'
```

```text
[pod/indexed-0-abcde/worker] processing shard 0
[pod/indexed-1-fghij/worker] processing shard 1
...
Failed PodFailurePolicy
```

The `indexed` Job names its pods after the index (`indexed-0-...`) and runs three at a time. The `flaky` Job has `backoffLimit: 6`, yet fails after one pod because exit code 42 matched the `FailJob` rule; without the policy it would have created seven pods over several minutes.

### 7.4 The CronJob and a manual run

```bash
kubectl apply -f stock-report-cronjob.yaml
kubectl -n lab08 get cronjob stock-report
kubectl -n lab08 create job stock-report-manual --from=cronjob/stock-report
kubectl -n lab08 wait --for=condition=complete job/stock-report-manual --timeout=120s
kubectl -n lab08 logs job/stock-report-manual
```

```text
NAME           SCHEDULE    TIMEZONE       SUSPEND   ACTIVE   LAST SCHEDULE   AGE
stock-report   0 2 * * *   Asia/Kolkata   False     0        <none>          5s
STOCK REPORT generated 2026-11-17T09:41:12Z
beans: 120 kg, milk: 80 l, cups: 2400
```

You never have to wait until 02:00 to test a CronJob: create a Job from it. To see the controller schedule for real, temporarily use `*/1 * * * *` and watch `kubectl get jobs -w` for a few minutes (and set it back).

Suspend and resume:

```bash
kubectl -n lab08 patch cronjob stock-report -p '{"spec":{"suspend":true}}'
kubectl -n lab08 patch cronjob stock-report -p '{"spec":{"suspend":false}}'
```

### 7.5 A DaemonSet on every node

```bash
kubectl apply -f node-agent-daemonset.yaml
kubectl -n lab08 rollout status ds/node-agent
kubectl -n lab08 get ds node-agent
kubectl -n lab08 get pods -l app.kubernetes.io/name=node-agent -o wide
kubectl -n lab08 logs -l app.kubernetes.io/name=node-agent --prefix --tail=1
```

```text
NAME         DESIRED   CURRENT   READY   UP-TO-DATE   AVAILABLE   NODE SELECTOR   AGE
node-agent   3         3         3       3            3           <none>          20s
[pod/node-agent-aaaaa/agent] 09:44:01 node-agent on c15-lab08-control-plane: disk and memory sample
...
```

Three nodes, three pods, one of them on the control plane because of the toleration. Remove the toleration and apply again: `DESIRED` becomes 2. Change the image or an environment variable and watch the rolling update node by node (`maxUnavailable: 1`):

```bash
kubectl -n lab08 set env ds/node-agent SAMPLE_INTERVAL=5
kubectl -n lab08 rollout status ds/node-agent
kubectl -n lab08 rollout history ds/node-agent
```

### 7.6 Add a node and see coverage follow

With kind you can add a node by creating the cluster with a third worker; on a real cluster, a new node gets its agent pod within seconds, with no change to the manifest. Check coverage with `kubectl get ds node-agent -o jsonpath='{.status.desiredNumberScheduled}{" of "}{.status.numberReady}{"\n"}'` and compare with `kubectl get nodes --no-headers | wc -l`.

## 8. Hands-on lab

**C15-LAB08: Migrations, reports and node agents** (tier: local-k8s, free, about 60 to 75 minutes). Full instructions: `labs/LAB08_Migrations_Reports_And_Node_Agents/README.md`.

You run the Brewbase schema migration (a stand-in) as a Job that gates the API deployment, add a nightly CronJob in the `Asia/Kolkata` time zone that writes a report and trigger it by hand, and deploy a DaemonSet node agent on every node including the control plane. You also try an Indexed parallel Job and a Job with a `podFailurePolicy`. Success: the Job completes once, the CronJob runs on a forced trigger, the DaemonSet has one pod per node, and `bash check.sh` prints only `PASS` lines.

```bash
cd labs/LAB08_Migrations_Reports_And_Node_Agents
bash setup.sh      # three-node cluster, namespace lab08, manifests in ~/c15-lab08
bash check.sh      # FAIL until you have deployed everything
```

`bash solution.sh` performs the lab; `bash cleanup.sh` removes it.

**In-browser practice.** No simulation is planned for this lesson; use the kind lab.

**Honest status.** Not run end to end (authored without Docker). All manifests validated offline against the Kubernetes 1.37 schemas; the behaviour (gating, manual CronJob run, `PodFailurePolicy`) is expected, not observed.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| Finished work restarts forever | a Deployment used for a one-off task | use a Job |
| `field is immutable` when editing a Job | Job pod templates cannot change | delete and recreate with a new name |
| Job pod restarts inside the same pod, logs of failures lost | `restartPolicy: OnFailure` reuses the pod | use `Never` for easier debugging, with a `backoffLimit` |
| Job retries for minutes on a permanent error | default `backoffLimit: 6` with back-off | `podFailurePolicy` with `FailJob`, lower `backoffLimit`, `activeDeadlineSeconds` |
| Migration ran twice or concurrently | non-idempotent migration, Job recreated | use a migration tool with a lock and version table; one Job per version |
| CronJob ran at the wrong hour | no `timeZone` (controller zone, usually UTC) | set `timeZone` |
| Overlapping runs | `concurrencyPolicy: Allow` | `Forbid` or `Replace` |
| CronJob stopped with "too many missed start times" | controller or cluster was down; no `startingDeadlineSeconds` | set a deadline; fix the cause |
| Hundreds of old Jobs and pods | history limits too high, no TTL | set limits and `ttlSecondsAfterFinished` |
| DaemonSet missing on control-plane nodes | no toleration for the control-plane taint | add the toleration |
| DaemonSet pods `Pending` on some nodes | node resources, taints or selectors | `describe pod`; DaemonSet pods are scheduled normally |
| DaemonSet update stuck | `maxUnavailable: 1` and one pod unhealthy | fix the pod; look at `rollout status` |
| Quota exceeded by finished Job pods | completed pods still count | TTL and lower history limits |
| Agent denied by Pod Security | needs `hostPath`/`hostNetwork`/privileged | separate namespace with a suitable Pod Security level (C15-L21) |

## 10. Best practices

- **Make every Job idempotent** and safe to run twice; Jobs are at-least-once.
- **Bound the work:** set `backoffLimit`, `activeDeadlineSeconds` and a `ttlSecondsAfterFinished`; use `podFailurePolicy` to fail fast on non-retriable errors and to ignore disruptions.
- **Gate dependent deployments explicitly** on migration Jobs (script, Helm hook or sync wave); keep migrations backward compatible.
- **Set `timeZone`, `concurrencyPolicy` and `startingDeadlineSeconds`** on every CronJob; alert on "time since last success".
- **Test CronJobs with `create job --from`**, never by waiting for the clock.
- **Limit history** and clean up finished Jobs so they do not fill namespaces and quotas.
- **Give DaemonSets requests, a priority class and the tolerations they need;** verify coverage against the node count.
- **Update agents with a deliberate `maxUnavailable`** and keep them in a namespace with an appropriate security level.

## 11. Knowledge check

Answers are in `exercises/L08_answers.md`.

1. **(Multiple choice)** Which `restartPolicy` values are valid in a Job's pod template? a) Always or Never  b) Never or OnFailure  c) Always or OnFailure  d) any of the three
2. **(Calculation)** A Job has `completions: 10`, `parallelism: 4` and each pod takes 30 seconds. Assuming no failures and enough capacity, how many waves of pods run and what is the minimum duration?
3. **(Scenario)** A Job has `backoffLimit: 3` and `restartPolicy: Never`. The pod fails every time. How many pods are created in total before the Job is marked failed, and with which reason?
4. **(Conceptual)** Explain why a migration Job and the new API Deployment applied together can fail, and give two ways to enforce the order.
5. **(Calculation)** A CronJob has `schedule: "0 2 * * *"` and no `timeZone`, on a cluster whose controller manager runs in UTC. At what time in `Asia/Kolkata` (UTC+05:30) does it run? What schedule with `timeZone: Asia/Kolkata` runs at 02:00 local time?
6. **(Multiple choice)** Which `concurrencyPolicy` skips a new run if the previous one is still running? a) Allow  b) Forbid  c) Replace  d) Skip
7. **(Scenario)** A CronJob stops creating Jobs after the controller manager was down for a day, and `kubectl describe` mentions too many missed start times. Explain and fix.
8. **(Practical)** Write the command that triggers the CronJob `stock-report` once now, waits for it and prints its output.
9. **(Scenario)** A node-agent DaemonSet shows `DESIRED 2` in a cluster of three nodes (one control plane, two workers). Why, and what do you add?
10. **(Practical)** Write a `podFailurePolicy` that fails the Job at once when container `main` exits with code 3 and does not count pod disruptions (evictions) toward the backoff limit.

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants a batch toolkit: a safe migration process, scheduled reports, and per-node agents, with tests proving each property.

**Requirements.** On the LAB08 cluster:

1. Write a `release.sh` that applies a versioned migration Job `migrate-v8` (name includes the version), waits for completion with a timeout, rolls out the API only on success, and on failure prints the Job's pod logs and exits non-zero without touching the API. Demonstrate success and a deliberate failure (a migration that exits 1).
2. Add a second CronJob `stock-report-hourly` with `concurrencyPolicy: Replace` and a job that sleeps 90 seconds; with a schedule of every minute, show what `Allow`, `Forbid` and `Replace` each do over five minutes (collect `kubectl get jobs` snapshots).
3. Use an Indexed Job with `completions: 8`, `parallelism: 4` and `backoffLimitPerIndex` so that shard 3 fails permanently (exit 1) but the others finish; explain the final Job status.
4. Deploy the node agent with `maxSurge: 1, maxUnavailable: 0`, change its image, and record that every node always had at least one agent pod ready during the rollout.
5. Write `check-batch.sh` that prints PASS/FAIL for: the migration completed once; the CronJob has a time zone and a concurrency policy; DaemonSet coverage equals the node count; no Job pods remain older than one hour (use `ttlSecondsAfterFinished`).
6. In one paragraph, state which of your jobs are idempotent and how you know.

**Acceptance criteria:** the failed-migration run leaves the API untouched; the concurrency experiment shows three different behaviours with evidence; the indexed Job ends in a `Failed` condition (or `Complete` per your policy) with an explanation of why; the DaemonSet rollout evidence is shown; `check-batch.sh` runs.

Hints: `exercises/L08_hints.md`. Reference solution: `exercises/L08_solution.md`.

## 13. Lesson summary

- A **Job** runs pods to completion: `completions`, `parallelism`, `backoffLimit` (retries, exponential back-off), `activeDeadlineSeconds`, `ttlSecondsAfterFinished`, `suspend`. Pod templates must use `Never` or `OnFailure` and are immutable. Jobs are at-least-once, so work must be idempotent.
- **Indexed Jobs** give each pod `JOB_COMPLETION_INDEX`; **`podFailurePolicy`** (stable 1.31) fails fast, ignores disruptions or counts failures per rule; **`successPolicy`** (stable 1.33) finishes early.
- Kubernetes does not order a migration Job before a Deployment; do it in the pipeline, a Helm hook or a GitOps sync wave, and keep migrations backward compatible.
- A **CronJob** creates Jobs on a five-field schedule; set `timeZone` (stable 1.27), `concurrencyPolicy` (Allow, Forbid, Replace), `startingDeadlineSeconds` and history limits; trigger tests with `kubectl create job --from=cronjob/...`.
- A **DaemonSet** runs one pod per matching node and follows node changes; it needs an explicit toleration for the control-plane taint; `RollingUpdate` with `maxUnavailable` and `maxSurge` controls updates; agents need requests and priority.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors), <https://kubernetes.io/docs/home/>: "Jobs", "CronJob" and "DaemonSet" under Workloads, including the sections on pod failure policy and success policy.
- **kind (Kubernetes IN Docker)** (Kubernetes SIGs), <https://kind.sigs.k8s.io/>: adding worker nodes to test DaemonSet coverage.
- Next lesson: [C15-L09](L09_Services_Endpointslices_And_Cluster_DNS.md).

