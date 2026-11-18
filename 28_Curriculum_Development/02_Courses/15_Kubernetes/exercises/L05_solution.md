# C15-L05 assignment: reference solution and marking notes

Authoring note: not run on a cluster; timings and outputs below are expected behaviour.

## Reference design

- `orders-api`: 4 replicas, `maxSurge: 1`, `maxUnavailable: 0` (max 5 pods, min 4 available), `minReadySeconds: 5`, readiness probe `GET /` every 2 s, `preStop` sleep 5, grace period 30 s, `progressDeadlineSeconds: 60`.
- `inventory-api`: 2 replicas, `strategy.type: Recreate` for part 5; `RollingUpdate` with `maxSurge: 1, maxUnavailable: 0` otherwise.

## Expected observations

| Experiment | Expected |
|---|---|
| Good rollout under load | zero `FAIL` lines; ReplicaSet samples show new 0/1/2/3/4 and old 4/3/2/1/0 with ready never below 4 and total never above 5 |
| Bad (a): image does not exist | new pod `ErrImagePull` then `ImagePullBackOff`; old pods keep serving; `rollout status` ends with `exceeded its progress deadline`; `describe pod` event "Failed to pull image" |
| Bad (b): readiness path 404 | new pod `Running` but `READY 0/1`; events show "Readiness probe failed: HTTP probe failed with statuscode: 404"; old pods keep serving; same deadline error |
| Recreate | a gap of roughly the old pods' termination time plus new pod start plus readiness, typically several seconds; `FAIL` lines appear |
| `maxSurge: 100%, maxUnavailable: 0` | peak 8 pods (4 old + 4 new); finishes after one readiness cycle |
| `maxSurge: 0, maxUnavailable: 1` | peak 4 pods, never fewer than 3 available; takes about four steps |

## Marking table (12 points)

| Criterion | Points |
|---|---|
| Both Deployments correct (probes, minReadySeconds, preStop, strategy) with numeric justification | 3 |
| Zero-failure good rollout with ReplicaSet samples | 2 |
| Both bad-version cases reproduced and explained with the right commands | 2 |
| `rollback.sh` works (non-zero exit on failure, annotation, returns to good image) | 2 |
| Recreate gap measured and use case stated | 1 |
| Surge comparison with peak pods and completion times | 2 |

## Common errors

- Forgetting the readiness probe on the bad-version case (b), so the bad pod is declared healthy and the rollout "succeeds".
- Claiming Kubernetes rolls back automatically after the deadline: it does not.
- Rounding percentages the wrong way (surge rounds up, unavailable rounds down).
- Changing the selector in a later edit and meeting the "field is immutable" error.
