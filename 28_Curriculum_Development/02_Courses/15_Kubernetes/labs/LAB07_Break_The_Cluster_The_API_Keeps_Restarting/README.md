# C15-LAB07: Break the cluster: the API keeps restarting

> Tier: `local-k8s` · Cost: free · Time: about 90 to 120 minutes · Lesson: [C15-L07](../../lessons/L07_Health_Resources_And_Quality_Of_Service.md) · **Troubleshooting lab (broken start)**
> **Status:** draft; scripts not run end to end (authored without Docker). `check.sh` is designed to fail after `setup.sh` and pass after `solution.sh`; that has not been demonstrated yet.

## Objective

Start from a symptom, not from instructions. Diagnose and fix a Brewbase namespace in which pods restart, one workload never starts, and orders fail intermittently. Then give every container sensible requests and limits and write a short incident note.

## The symptom

> "Orders fail intermittently, the barista board never updates, and the pods keep changing."

The namespace is `lab07`. There is more than one fault. They hide each other: fixing one reveals the next.

## Environment and cost

Ubuntu 24.04, Docker, 4 GB free RAM, internet. Free.

## Prerequisites

C15-L07 (probes, resources, QoS, quota), C15-L04 to L06. The Brewbase components are stand-ins (busybox and NGINX) so the lab runs without the real images: `orders-api` on 3000, `inventory-api` on 5000 (slow to start, like the .NET service), `web` on 80, and a `worker`. A pod `loadgen` is provided to send requests through the Services.

## Tools and versions

kind v0.33.0, Kubernetes v1.37.0, kubectl v1.37.0, `busybox:1.37.0`, `nginx:1.30.6-alpine`, `python3` (check script only).

## Setup

```bash
bash setup.sh
```

It creates the cluster and the broken namespace and prints the symptom report. Do **not** read `files/*.yaml`, `solution.sh` or `exercises/L07_solution.md`: the point is to find the faults with `kubectl`.

## Method (what to do, not what is wrong)

1. State the symptom precisely. What works? What does not? `kubectl -n lab07 get pods -o wide`.
2. For each pod that is not healthy read, in this order: `kubectl describe pod` (State, Last State, Reason, Exit Code, Events), `kubectl logs --previous`, then the Events of the namespace sorted by time.
3. Classify each finding with the lesson's table: scheduling, probe, resource, admission/quota, or application.
4. Change **one** thing at a time, write down the hypothesis and the evidence in `~/c15-lab07/incident.md` as you go, and check that the symptom changed.
5. When the cluster is healthy, give every container CPU and memory **requests and limits** (with `requests <= limits`, justified from what you observed), and confirm there are no restarts under load.
6. Finish the incident note: sections `Symptom`, `Causes`, `Fix`, `Prevention`.

Useful commands:

```bash
kubectl -n lab07 get pods -w
kubectl -n lab07 describe pod <name>
kubectl -n lab07 logs <pod> --previous
kubectl -n lab07 get events --sort-by=.metadata.creationTimestamp
kubectl -n lab07 describe resourcequota
kubectl -n lab07 get pod <name> -o jsonpath='{.status.qosClass}{"\n"}'
```

## Validation

```bash
bash check.sh                     # observes restarts for 90 seconds
OBSERVE_SECONDS=300 bash check.sh # the full five-minute observation
```

Checks: all four Deployments ready (including the `worker`); CPU and memory requests and limits on every container, none with request above limit; the `orders-api` liveness probe targets the port the application listens on; all pods Running; zero failed requests through the Services and zero restarts during the observation window; no OOMKilled container records; `incident.md` with the four sections. It **must fail** right after `setup.sh`.

## Troubleshooting the lab itself

| Symptom | Cause | Fix |
|---|---|---|
| `check.sh` fails on `loadgen` | the pod was deleted | recreate: `kubectl -n lab07 run loadgen --image=busybox:1.37.0 -- sleep 86400` |
| You changed a ConfigMap and nothing changed | env vars are read at container start | restart the Deployment (lesson C15-L06) |
| `forbidden: exceeded quota` when creating something | the namespace quota applies to you too | read `kubectl describe resourcequota` |
| You are stuck | the hints are graded | `exercises/L07_hints.md` |

## Cleanup

```bash
bash cleanup.sh            # deletes the cluster and ~/c15-lab07
bash cleanup.sh --cleaned
```

## Stretch goals

- Add a `LimitRange` with defaults so that containers without resources get sensible values, then show what changes in `describe pod`.
- Write a 10-line `smoke.sh` that would have caught all four faults before release.
- Use `kubectl top pod` after installing metrics-server (C15-L24) to compare real usage with your requests.

## Honest status

Authored without Docker. Verified offline: manifests parse and validate against the Kubernetes 1.37 schemas; scripts pass `bash -n`; the resource-settings analysis in `check.sh` was run against sample JSON. Not run: the actual fault behaviour (liveness kills, startup window, OOM kill by `tail /dev/zero` under a 64Mi limit, the quota rejection of the worker) and therefore the guarantee that `check.sh` fails after setup and passes after the solution.
