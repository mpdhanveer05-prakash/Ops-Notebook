# C15-L08 Jobs, CronJobs and DaemonSets: knowledge check answers

1. **b.** A Job's pods must finish, so `restartPolicy` must be `Never` or `OnFailure`; `Always` would restart a container that exited successfully.

2. 10 completions at 4 in parallel: waves of 4, 4 and 2 pods, so **3 waves**, and a minimum duration of about 3 x 30 s = **90 seconds** (the Job controller starts a new pod as soon as one finishes, so with equal durations the waves are aligned, and in practice start-up time adds a little).

3. The first attempt plus 3 retries: the Job fails after the **fourth** failed pod, so **4 pods** are created, and the Job condition `Failed` has reason `BackoffLimitExceeded`. (With back-off delays of 10 s, 20 s and 40 s between them.)

4. Kubernetes does not order different objects: both start at once, so the API pods can start before the schema changes and fail or return errors. Ways to enforce order (any two): the deploy script applies the Job, `kubectl wait --for=condition=complete job/...`, then applies the Deployment; a Helm `pre-upgrade` hook Job; an Argo CD `PreSync` hook or sync waves (or Flux Kustomization dependencies); the application or an init container checks the schema version before starting. Add backward-compatible migrations so old pods can keep serving during the run.

5. Run time is 02:00 UTC, which is 02:00 + 05:30 = **07:30** in Asia/Kolkata. With `timeZone: Asia/Kolkata`, `0 2 * * *` itself already means 02:00 local (20:30 UTC the day before). The equivalent UTC schedule would be `30 20 * * *`.

6. **b.** `Forbid` skips the new run while the previous is active. `Allow` runs concurrently and `Replace` stops the old Job and starts the new one. There is no `Skip` value.

7. Without `startingDeadlineSeconds` the controller counts the schedules it missed since the last run, and when there are more than 100 missed start times it stops scheduling and reports an error. Fix: set a sensible `startingDeadlineSeconds` (for example 300 or a few hours) so only runs inside that window are considered, remove the cause of the downtime, and, to recover, update or recreate the CronJob (and trigger a manual Job for the missed work if needed).

8. `kubectl -n lab08 create job stock-report-manual --from=cronjob/stock-report && kubectl -n lab08 wait --for=condition=complete job/stock-report-manual --timeout=120s && kubectl -n lab08 logs job/stock-report-manual`.

9. The DaemonSet pods do not tolerate the control-plane taint (`node-role.kubernetes.io/control-plane:NoSchedule`), so the two workers are covered but the control-plane node is not. Add a toleration with `key: node-role.kubernetes.io/control-plane`, `operator: Exists`, `effect: NoSchedule` to the pod template.

10. ```yaml
    podFailurePolicy:
      rules:
        - action: FailJob
          onExitCodes:
            containerName: main
            operator: In
            values: [3]
        - action: Ignore
          onPodConditions:
            - type: DisruptionTarget
    ```
    `restartPolicy: Never` is required in the pod template.
