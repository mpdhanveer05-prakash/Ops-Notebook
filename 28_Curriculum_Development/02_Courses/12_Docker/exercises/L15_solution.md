# C12-L15 Break the machine: orders stuck in PENDING: reference solution and marking notes

`labs/LAB15_Break_The_Machine_Orders_Stuck_In_PENDING/solution.sh` installs the healthy configuration (`files/solution_compose.yaml`, the same as the C12-LAB13 result) and writes a sample incident note. The Docker and Compose behaviour was not run during authoring; the exact start-up messages quoted below are what the design predicts and must be confirmed on the first real run.

## The four faults

| # | Family | Service and setting | Mechanism | Evidence that proves it |
|---|---|---|---|---|
| 1 | Dependency ordering plus health | `inventory-api`: `DROP_READINESS: "1"` | `/readyz` returns 503, the service is `unhealthy`, and `worker` (`depends_on: inventory-api: service_healthy`) is never started | `ps -a` shows `worker` as `Created`; `inspect` health log of `inventory-api` shows the failing check; `/healthz` returns 200 while `/readyz` returns 503 |
| 2 | Configuration | `worker`: `QUEUE_HOST: rabbitmq` (the service is `queue`) | The worker cannot resolve the host, so it loops on errors and consumes nothing | `docker compose logs worker` repeats a name resolution error for `rabbitmq`; `exec env` shows the value; `config --services` shows `queue` |
| 3 | Resource (crash) | `worker`: `WORKER_CRASH_RATE: "0.3"` | The worker exits with status 1 on about three messages in ten, so some orders are lost mid-processing and the restart count rises | Log line `WORKER_CRASH_RATE triggered, exiting`; `inspect` shows `RestartCount` growing; some orders stay `PENDING` |
| 4 | Resource (concurrency) | `orders-api`: `FAIL_DB_POOL_SIZE: "1"` | Only one request may use the database at a time; concurrent requests get their connection dropped and nginx reports 502 | `web` log "upstream prematurely closed connection"; `orders-api` log "database pool exhausted"; a single `curl` works, four at once show 502s |

The faults mask each other, so the natural order of discovery is 1 (worker missing), then 2 (worker runs but consumes nothing), then 3 (orders still lost), with fault 4 found independently through the 502 symptom and confirmed with concurrent requests.

## Reference repair

Replace the four settings by installing the healthy file, or edit `compose.yaml`:

```yaml
  inventory-api:     # remove DROP_READINESS
  worker:            # QUEUE_HOST: queue ; remove WORKER_CRASH_RATE
  orders-api:        # remove FAIL_DB_POOL_SIZE
```

Then `docker compose up -d` (this recreates the three services) and wait until `docker compose ps` shows everything healthy. Verify with the smoke test and with the concurrent test:

```bash
seq 1 20 | xargs -P4 -I{} curl -s -o /dev/null -w '%{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders | sort | uniq -c
```

```text
     20 201
```

(Illustrative.) The 20 newest orders reach `CONFIRMED` within seconds. Orders created during the faulty period may remain `PENDING` or have been lost with the crashing worker; the note should say what was done about them (here: nothing, they are test orders; in production they would be reconciled from the database).

## Marking notes

| Criterion | Marks |
|---|---|
| Service restored: all checks pass, 20 concurrent orders `CONFIRMED` | 3 |
| Evidence table of at least eight rows leading from symptom to causes | 3 |
| Each of the four faults named with family, service, setting, mechanism and proof | 4 |
| One change at a time, with the symptom's evolution recorded | 2 |
| Prevention: at least four concrete controls with owner roles | 2 |
| `smoke.sh` that fails at the first failing hop, run before and after | 1 |

Common deductions: restarting everything at the start (no evidence), fixing by adding `restart: always` or a sleep, raising a timeout instead of finding the cause, a Timeline without commands or outputs, prevention items that are wishes ("be more careful"), only one `curl` used to "prove" the 502 fix, and removing `depends_on` from the worker instead of fixing the unhealthy dependency.

## Model Causes section (about 130 words)

1. `inventory-api` had `DROP_READINESS` set; its readiness endpoint answered 503, so the service was unhealthy and `worker`, which waits for it to be healthy, was never created. 2. After that was fixed, the worker's `QUEUE_HOST` was `rabbitmq` while the queue service is named `queue`; the name did not resolve and no message was consumed. 3. `WORKER_CRASH_RATE=0.3` made the worker exit on about three messages in ten, losing those orders. 4. `FAIL_DB_POOL_SIZE=1` allowed one database request at a time; concurrent requests had their connection dropped, which nginx reported as 502. All four were configuration left in the Compose file; none was caught because no test placed concurrent orders and checked their final status.
