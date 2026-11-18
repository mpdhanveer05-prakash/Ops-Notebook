# C15-LAB05: Ship and roll back the orders API

> Tier: `local-k8s` · Cost: free · Time: about 60 minutes · Lesson: [C15-L05](../../lessons/L05_Deployments_ReplicaSets_And_Rolling_Updates.md)
> **Status:** draft; scripts not run end to end (authored without Docker).

## Objective

Deploy `orders-api` v1, roll out v2 while a request loop runs, roll out a broken v3 that never becomes ready, watch the rollout stall, and roll back. Success: the loop records no failed requests and the rollout history shows the undo.

## Environment and cost

Ubuntu 24.04 with Docker, 4 GB free RAM, internet. Free.

## Prerequisites

C15-L04 (pods, probes in brief, graceful termination) and C15-L05. The real Brewbase images are not published yet; NGINX versions stand in for `orders-api` versions because its `Server` response header shows the version (`nginx/1.30.5` is v1, `nginx/1.30.6` is v2). A Service is used only as a stable address for the loop; C15-L09 teaches Services fully.

## Tools and versions

kind v0.33.0, Kubernetes v1.37.0, kubectl v1.37.0, `nginx:1.30.5-alpine` (v1), `nginx:1.30.6-alpine` (v2), `busybox:1.37.0`. The "broken v3" image tag `nginx:1.30.6-alpine-broken` deliberately does not exist.

## Steps

`bash setup.sh` creates the cluster, namespace `lab05` and copies `orders-api.yaml` (v1) and `loadloop.yaml` to `~/c15-lab05`.

1. **Read the Deployment.** Find `replicas`, the strategy (`maxSurge: 1`, `maxUnavailable: 0`), `minReadySeconds`, `progressDeadlineSeconds: 30`, the readiness probe and the `preStop` hook. Predict how many pods exist at most during a rollout (4) and the least that are ready (3).
2. **Deploy v1 and start the loop.**

   ```bash
   kubectl apply -f ~/c15-lab05/orders-api.yaml
   kubectl -n lab05 rollout status deploy/orders-api
   kubectl apply -f ~/c15-lab05/loadloop.yaml
   kubectl -n lab05 logs -f loadloop     # leave this running in a second terminal (Ctrl-C to stop watching)
   ```

   Expected log lines: `10:31:02 OK   Server: nginx/1.30.5`.
3. **Roll out v2.** In another terminal watch `kubectl -n lab05 get rs -w`, then:

   ```bash
   kubectl -n lab05 set image deploy/orders-api orders-api=nginx:1.30.6-alpine
   kubectl -n lab05 annotate deploy/orders-api kubernetes.io/change-cause="v2: nginx 1.30.6" --overwrite
   kubectl -n lab05 rollout status deploy/orders-api
   ```

   Watch the old ReplicaSet scale down and the new one scale up one pod at a time; the loop's `Server:` value changes from 1.30.5 to 1.30.6 with no `FAIL` lines.
4. **Roll out the broken v3.**

   ```bash
   kubectl -n lab05 set image deploy/orders-api orders-api=nginx:1.30.6-alpine-broken
   kubectl -n lab05 annotate deploy/orders-api kubernetes.io/change-cause="v3: broken image" --overwrite
   kubectl -n lab05 rollout status deploy/orders-api --timeout=60s
   kubectl -n lab05 get pods
   kubectl -n lab05 describe deploy orders-api | grep -A3 Conditions
   ```

   Expected: `rollout status` waits and then reports `error: deployment "orders-api" exceeded its progress deadline`; one new pod is in `ErrImagePull`/`ImagePullBackOff`, three old pods are still `Running` and Ready, and the loop is still green. The `Progressing` condition has reason `ProgressDeadlineExceeded`.
5. **Roll back.**

   ```bash
   kubectl -n lab05 rollout undo deploy/orders-api
   kubectl -n lab05 rollout status deploy/orders-api
   kubectl -n lab05 rollout history deploy/orders-api
   ```

   History lists revisions 1, 3 and 4: the undo re-applied the v2 template as a new revision 4 (and revision 2 disappears because its template became revision 4).
6. **Count failures.** `kubectl -n lab05 logs loadloop | grep -c FAIL` must print `0`.

## Validation

```bash
bash check.sh
```

Checks: image back to `nginx:1.30.6-alpine`, three ready replicas, at least three revisions in the history, a ReplicaSet for the broken image, at least 100 successful loop requests, zero failures, and both `nginx/1.30.5` and `nginx/1.30.6` seen by the loop.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Rollout never finishes in step 3 | image pull is slow, or `minReadySeconds` plus probes add time | wait; `kubectl describe pod` |
| A few `FAIL` lines in the loop | `preStop` removed, or `maxUnavailable` set above 0 | restore `maxUnavailable: 0` and the 5 s hook |
| `rollout undo` says "no rollout history found" | `revisionHistoryLimit: 0` | keep a positive limit |
| `kubectl rollout history` shows `<none>` change-cause | no annotation | `kubectl annotate ... kubernetes.io/change-cause=...` after each change |
| Loop pod `Completed` or missing | the pod was deleted or evicted | `kubectl apply -f loadloop.yaml` again |

## Cleanup

```bash
bash cleanup.sh            # deletes the cluster and ~/c15-lab05
bash cleanup.sh --cleaned
```

## Stretch goals

- Change `maxSurge: 0, maxUnavailable: 1` and compare how many pods exist, and how long the rollout takes.
- Use `kubectl rollout pause`, change the image, apply a second change (resources), then `resume`: how many ReplicaSets were created?
- Switch to `strategy: Recreate` and measure the gap in the loop.

## Honest status

Authored without Docker. Verified offline: YAML parsed; Deployment, Service and Pod validated against the Kubernetes 1.37 schemas; scripts pass `bash -n`. Not run: the rollout behaviour, the zero-failure result and the exact `rollout status`/`history` outputs described above.
