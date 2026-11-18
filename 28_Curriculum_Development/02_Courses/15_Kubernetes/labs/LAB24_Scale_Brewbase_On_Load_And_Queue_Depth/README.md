# C15-LAB24 Scale Brewbase on load and queue depth

> Lesson: C15-L24 Autoscaling pods · Tier: `local-k8s` · Cost: free · About 90 to 120 minutes · Status: draft

## Objective

Add an HPA with a tuned scale-down window to `orders-api`, load it and watch replicas rise and fall; run the Vertical Pod Autoscaler in `Off` mode to get request recommendations for `inventory-api`; and use KEDA to scale the `worker` from zero on RabbitMQ queue depth and back to zero.

## Environment and cost

Ubuntu 24.04 with Docker Engine, `git`, `openssl` and internet access. About 3 GB RAM (two kind nodes plus RabbitMQ) and 2 GB of downloads. Public images only. RabbitMQ uses a made-up lab user (`brew` / `lab-only-pass`); no real secrets, no accounts, no paid services.

## Prerequisites

C15-L24 read (sections 4 and 7), C15-L23, C15-L17.

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (digest in `files/lib.sh`), kubectl v1.37.0, metrics-server v0.8.0 (check for a newer release), VPA 1.8.1, KEDA 2.21.1. **Status:** manifests parsed offline and scripts syntax-checked; **not run** against Docker or in CI. Unverified: the VPA install script on Kubernetes 1.37, the KEDA RabbitMQ `http` connection settings, and the timings.

## What you will build

```text
cluster c15-lab24 (control plane + 1 worker), metrics-server, VPA, KEDA
brewbase: orders-api (HPA 1-6, CPU 50%), inventory-api (VPA Off), rabbitmq, worker (ScaledObject 0-6, 5 msgs per replica)
```

## Steps

1. **Set up.** `bash setup.sh`. Expected: metrics-server, VPA and KEDA ready; `kubectl top nodes` works within a minute.
2. **HPA.** Write `files/hpa.yaml` yourself first (CPU 50%, min 1, max 6, scale-down window 60 s) and apply it. Start load with three Pods running `while true; do wget -q -O- http://orders-api >/dev/null; done`. In another terminal run `kubectl -n brewbase get hpa orders-api -w` and record time and replicas. Delete the load Pods and record the scale-in. Compute the expected replica count from the numbers you see (`ceil(current * metric / target)`).
3. **VPA.** Apply the `VerticalPodAutoscaler` with `updateMode: "Off"` for `inventory-api`. After a few minutes read `kubectl -n brewbase describe vpa inventory-api`. The stand-in requests 300m CPU and 256Mi; compare with Target.
4. **KEDA.** Create the queue (`source files/mq.sh; mq_declare`), apply the Secret, TriggerAuthentication and ScaledObject (`files/keda.yaml`). The worker should go to 0. Publish 30 messages (`mq_publish 30`), watch it scale to `ceil(30/5)=6` (capped by max 6 and by the metric's updates), then `mq_purge` and watch it return to 0.
5. **Check.** `bash check.sh`. `bash solution.sh` performs steps 2 to 4.

## Validation

`check.sh` verifies `kubectl top` works; the HPA's scale-down window is below the 300 s default; HPA `SuccessfulRescale` events include both "above target" and "below target"; the VPA has a recommendation and is in `Off` mode; the ScaledObject is Ready; the worker is at zero; and the worker Deployment has a "Scaled up replica set" event. It prints `PASS`/`FAIL` and exits non-zero on failure (VPA recommendation is awaited up to five minutes).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `kubectl top` unavailable | metrics-server not Ready or TLS error | Check its logs; the `--kubelet-insecure-tls` patch is applied by setup |
| HPA `<unknown>` | No requests or no metrics yet | Wait a minute; requests are set on `orders-api` |
| No scale-out | Load too light | Use three load Pods; check `kubectl top pods` |
| VPA no recommendation | Recommender needs data | Wait; `kubectl -n kube-system get pods` for `vpa-*` |
| ScaledObject not Ready | Cannot reach RabbitMQ or queue missing | `mq_declare`; `kubectl describe scaledobject worker`; operator logs in `keda` |
| Worker stays at 1 | Messages still in the queue | `mq_purge` |

## Cleanup

`bash cleanup.sh` deletes the cluster and the cloned VPA sources.

## Stretch goals

- Add a second HPA metric (memory) and observe which one wins.
- Change `behavior.scaleDown` to a policy of 1 Pod per 60 s and time the scale-in.
- Switch `inventory-api` to `updateMode: "Initial"` and see the new requests on a fresh Pod.
