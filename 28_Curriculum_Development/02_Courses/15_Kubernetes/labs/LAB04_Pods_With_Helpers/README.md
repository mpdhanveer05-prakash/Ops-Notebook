# C15-LAB04: Pods with helpers

> Tier: `local-k8s` · Cost: free · Time: about 75 minutes · Lesson: [C15-L04](../../lessons/L04_Pods_The_Unit_Of_Scheduling.md)
> **Status:** draft; scripts not run end to end (authored without Docker).

## Objective

Run a Brewbase `orders-api` stand-in as a pod template with an **init container** that waits for a database, a **native sidecar** that tails a log file, and a **graceful shutdown** (preStop hook and grace period). Debug a container that has no shell with `kubectl debug`. Success: a request loop records zero failed requests while an `orders-api` pod is deleted.

## Environment and cost

Ubuntu 24.04, Docker, 4 GB free RAM, internet (Docker Hub, registry.k8s.io). Free.

## Prerequisites

C15-L03 (applying manifests, labels), C15-L04 lesson. The real Brewbase images are not yet published, so the lab uses `busybox:1.37.0` stand-ins with the same ports and behaviour in the part we study: `orders-api` on 3000, a "PostgreSQL" on 5432.

## Tools and versions

kind v0.33.0, Kubernetes v1.37.0, kubectl v1.37.0, `busybox:1.37.0`, `registry.k8s.io/pause:3.10` (an image with no shell). Native sidecar containers are stable since Kubernetes 1.33; ephemeral containers since 1.25.

## What you will build

```text
namespace lab04
  Pod db (starts listening after 20 s)  <- Service db:5432
  Deployment orders-api (2 replicas)
     init container  wait-for-db     (exits 0 when db:5432 answers)
     native sidecar  log-tail        (restartPolicy: Always, tails /var/log/app/app.log)
     container       orders-api      (serves /healthz on 3000, writes the log, handles SIGTERM, preStop sleep 5)
  Pod pausebox (no shell)   <- kubectl debug attaches an ephemeral container
  Pod loadloop              <- calls orders-api:3000 every 200 ms, prints OK/FAIL
```

## Steps

`bash setup.sh` creates the cluster, namespace, `db` and `pausebox`, and writes `~/c15-lab04/orders-api-starter.yaml`.

1. **Read the starter**, then complete it so it has the three features (the finished version is `files/orders-api.yaml`; try first, then compare):

   - init container `wait-for-db`: `until nc -z db 5432; do sleep 2; done`
   - sidecar: an entry in `initContainers` named `log-tail` with `restartPolicy: Always`, mounting the same `emptyDir` as the app
   - `lifecycle.preStop.exec.command: ["sleep","5"]` and `terminationGracePeriodSeconds: 30`

2. **Apply and watch the start-up order:**

   ```bash
   kubectl apply -f ~/c15-lab04/orders-api-starter.yaml
   kubectl -n lab04 get pods -w
   ```

   Typical progression of one pod: `Init:0/2` (waiting for db), `Init:1/2` (sidecar running), then `PodInitializing` and `Running` with `READY 2/2` (sidecar plus app). The db stand-in needs 20 seconds, so the init phase is visible.

3. **Read the logs of each container:**

   ```bash
   kubectl -n lab04 logs deploy/orders-api -c wait-for-db
   kubectl -n lab04 logs deploy/orders-api -c log-tail --tail=5
   ```

4. **Debug a container with no shell:**

   ```bash
   kubectl -n lab04 exec pausebox -- sh            # fails: no shell in the image
   kubectl -n lab04 debug pausebox --image=busybox:1.37.0 --target=pause -c debugger --profile=general -- sh -c 'ps; echo debug-done'
   kubectl -n lab04 logs pausebox -c debugger
   ```

   With `--target=pause` the debug container shares the process namespace of the target, so `ps` lists the target's process.

5. **Graceful shutdown under load:**

   ```bash
   kubectl apply -f files/loadloop.yaml
   kubectl -n lab04 get pods -l app.kubernetes.io/name=orders-api
   ```

   Delete **one** pod by name (not both):

   ```bash
   kubectl -n lab04 delete pod <one orders-api pod name>
   kubectl -n lab04 logs loadloop | grep -c FAIL
   ```

   Expected: `0`. Then remove the `preStop` hook, redeploy, repeat, and count again (a few `FAIL` lines is possible and is the point: the endpoint removal race, lesson section 4.7). Put the hook back.

## Validation

```bash
bash check.sh
```

Checks: two ready replicas; init container `wait-for-db`; a native sidecar; a `preStop` hook and a grace period; the sidecar's log shows the heartbeat; an ephemeral container exists on `pausebox`; the loop recorded at least 50 successful requests and **zero** failures; an `orders-api` pod was killed while the loop ran.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Pod stuck at `Init:0/2` | db stand-in not listening yet, or the Service name is wrong | wait 20 s; `kubectl -n lab04 logs <pod> -c wait-for-db` |
| `READY 1/2` forever | readiness probe failing | `kubectl -n lab04 describe pod`; check port 3000 and `/healthz` |
| `kubectl debug` says ephemeral containers are not supported | very old cluster or kubectl | use the pinned versions |
| `loadloop` shows FAIL right at start | the Service had no ready endpoint yet | start the loop after `rollout status` |
| `loadloop` shows FAIL during the delete | `preStop` missing or too short, or only one replica left | keep 2 replicas and the 5 s hook |
| Sidecar container restarts | `tail` exits (file missing) | the sidecar command creates the file first (`touch`) |

## Cleanup

```bash
bash cleanup.sh            # deletes the cluster and ~/c15-lab04
bash cleanup.sh --cleaned
```

## Stretch goals

- Remove `restartPolicy: Always` from the sidecar and observe why the pod can never become Ready (the init container never exits).
- Add `kubectl debug node/c15-lab04-worker -it --image=busybox:1.37.0` and look at the node's filesystem under `/host`.
- Change `terminationGracePeriodSeconds` to 3 and `preStop` to `sleep 10`: what does the kubelet do, and which event proves it?

## Honest status

Authored without Docker. Verified offline: YAML parsed and the Deployment, Services and Pods validated against the Kubernetes 1.37 schemas; shell snippets syntax-checked with `bash -n`/`sh -n`. Not run: everything on a cluster. In particular whether busybox `httpd` as a child of the `sh` wrapper shuts down cleanly on `trap` and whether the zero-failure result holds are unverified.
