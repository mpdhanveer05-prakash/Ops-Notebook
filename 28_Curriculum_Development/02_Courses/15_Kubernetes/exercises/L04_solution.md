# C15-L04 assignment: reference solution and marking notes

Authoring note: not run on a cluster; behaviours below are expected, not observed.

## Reference design

The Deployment is the lab's `files/orders-api.yaml` with `orders-api` replaced by `inventory-api`, port 5000, and the init container

```sh
i=0
until nc -z db 5432; do
  i=$((i+1)); [ "$i" -gt 30 ] && { echo "db not reachable after 60s"; exit 1; }
  sleep 2
done
```

Grace period: `preStop` sleep 5 s (propagation) + drain 10 s (slowest request) + margin 10 s = 25 s, so `terminationGracePeriodSeconds: 30` leaves 5 s spare. The notes must show a calculation of this shape, not a copied number.

## Expected fault write-ups

| Fault | Symptom | Revealing command | Fix |
|---|---|---|---|
| Service name wrong (`database`) | pod stays `Init:0/2` then the init container exits 1 after 60 s (`Init:Error`) | `kubectl logs <pod> -c wait-for-db` repeats "waiting"; `kubectl get svc` shows `db` only | correct the host name |
| Init container `exit 1` | `Init:Error`, then `Init:CrashLoopBackOff` | `kubectl logs --previous -c <init>`; `describe` Last State exit code 1 | fix the step |
| Process ignores SIGTERM (no trap, shell PID 1) | pod `Terminating` about 30 s on every delete; container ends with exit 137 | time the delete; `describe` shows `Killing`; no "got SIGTERM" message | `exec`/trap TERM; `preStop`; correct grace period |

## Marking table (12 points)

| Criterion | Points |
|---|---|
| Deployment Ready with init container, native sidecar, probe, preStop, grace period | 3 |
| Grace-period calculation justified | 1 |
| Zero-failure loop evidence; honest comparison without preStop | 2 |
| Three fault write-ups with commands and fixes | 3 |
| Ephemeral container with `ps` output | 1 |
| Evidence in `-o yaml` (sidecar `restartPolicy: Always`, ephemeral container) | 1 |
| Notes clear and reproducible | 1 |

## Common errors

- Putting the sidecar under `containers` (then there is no start ordering and no `restartPolicy` on it).
- A preStop longer than the grace period, so SIGKILL arrives before SIGTERM handling.
- Reading logs of the new container instead of `--previous`.
- Concluding that `preStop` is useless because a run with a second healthy replica showed zero failures anyway; the race is probabilistic, so repeat the experiment several times and with a single replica to see it.
