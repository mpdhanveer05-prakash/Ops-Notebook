---
id: C12-L15
course: C12
module: C12-M5
title: Troubleshooting a multi-container application
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C12-L14]
environment: local-containers
cost: "Free. Docker Engine with the Compose v2 plugin and public images; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin", "curl", "jq (optional)"]
diagrams: [C12-D12]
labs: [C12-LAB15]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Troubleshooting a multi-container application

## 1. Lesson introduction

It is 09:40 on a Monday. A tester messages the Brewbase team: "I place an order and it just says PENDING. Forever. Sometimes the page shows 502 instead." The stack was fine on Friday. Seven services are running; `docker compose ps` is mostly green. Where do you look first?

Most people look wherever they last had trouble, which is the same as guessing. A multi-container application has many places a fault can hide, and the symptom the user sees is usually **far from the cause**: an order that never confirms can be a queue name typo, a worker that crashes, a dependency that never became healthy, or a database pool that is too small. The skill you build in this lesson is not knowing every possible fault. It is a **method**: start from the symptom, follow the request path one service at a time, collect evidence at each hop, change one thing, and check the result.

You will learn the Brewbase request path as a map, the commands that show what each container is doing, the four families of fault (configuration, ordering, health checks and resources), the health checks that lie, and how to write an incident note that helps the next person. Then you will practise on a stack that has been broken on purpose.

**The problem this lesson solves:** being unable to locate the cause of a failure in a system of many cooperating containers, and therefore making random changes that hide evidence and sometimes make things worse.

## 2. Prerequisites

- [C12-L14](L14_Compose_For_Development_CI_And_Multiple_Environments.md): Compose files, overrides, profiles and `docker compose config`; [C12-L13](L13_Compose_V2_Fundamentals_The_Brewbase_Stack_In_One_File.md): health checks, `depends_on` conditions and the Brewbase stack.
- [C12-L11](L11_Container_Networking_Port_Publishing_And_Service_Discovery.md): name, route and listener questions; [C12-L06](L06_Diagnosing_Containers_That_Crash_Exit_Or_Hang.md): exit codes and `docker inspect`.
- A Linux machine with Docker Engine and Compose v2.

**Self-check:**

1. A container exits with code 137. What does that number mean? (128 + 9: the process received signal 9, SIGKILL. Typical causes are the kernel's out-of-memory killer or a forced `docker kill` or stop timeout.)
2. What is the difference between "connection refused" and "connection timed out"? (Refused: the host answered and nothing listens on that port. Timed out: no answer at all, usually a missing route or a dropped packet.)
3. Which command lists containers including those that already exited? (`docker compose ps -a`, or `docker ps -a`.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose a degraded Compose stack from a user-facing symptom by following the request path service by service.
2. Distinguish configuration, dependency-ordering, health-check and resource faults using `compose logs`, `events` and `inspect`.
3. Restore service and write an incident note with cause and prevention.

## 4. Conceptual explanation

### 4.1 Triage: symptom first, one change at a time

A good troubleshooting session has the same shape every time.

1. **State the symptom precisely.** "Orders stay PENDING" is better than "the app is broken". Note what **works**: can you load the page? Does creating an order return an id? Does the database contain it? Each answer shrinks the search.
2. **Reproduce it yourself** and keep the exact command, so that you can repeat it after each change.
3. **Follow the request path** from the user's side inwards, checking each hop for evidence. Do not jump to the hop you suspect.
4. **Form one hypothesis** from the evidence, and write down what you expect to see if it is true.
5. **Change one thing**, then re-run the reproduction. If you change two things you will not know which helped.
6. **Record what you saw** (time, command, output). You will need it for the incident note, and it stops you repeating dead ends.
7. **Fix the cause, not the symptom**, and then ask what would have caught it earlier.

Two habits hurt most: restarting everything at the first sign of trouble (it destroys the logs and the state that held the evidence), and "fixing" by editing several settings at once.

### 4.2 The Brewbase request path

Troubleshooting is easier when you hold the whole path in your head. Brewbase handles one order like this (the diagram in section 5 shows it):

1. The browser sends `POST /api/orders` to `web` (nginx), which proxies to `orders-api`.
2. `orders-api` inserts a row in PostgreSQL with status `PENDING` and publishes a message to the queue (RabbitMQ). It answers `201` with the order id. From here on the user sees `PENDING`.
3. The `worker` takes the message from the queue and asks `inventory-api` to reserve stock.
4. The worker updates the order in PostgreSQL to `CONFIRMED` (or `REJECTED` with a reason).
5. The web page polls `GET /api/orders/<id>` through the same chain and shows the new status.

Every hop has its own failure signature:

| Hop | When it fails, the user sees | Where the evidence is |
|---|---|---|
| browser to `web` | the page does not load or a connection error | `docker compose ps`, published port, host firewall |
| `web` to `orders-api` | **502 Bad Gateway** (or 504) | `web` logs ("upstream prematurely closed", "connect() failed"), `orders-api` health and logs |
| `orders-api` to PostgreSQL | `500` or `503` from the API; order not created | `orders-api` logs, `postgres` logs, `/readyz` body |
| `orders-api` to the queue | order created and `PENDING` forever, no message | `orders-api` logs; queue contents |
| queue to `worker` | `PENDING` forever | `worker` state (running? crash-looping?), `worker` logs, queue length |
| `worker` to `inventory-api` | `PENDING` or `REJECTED` | `worker` logs, `inventory-api` health and logs |
| `worker` to PostgreSQL | `PENDING` although the worker says it processed | `worker` logs; database row status |

The two symptoms of the introduction are therefore different problems: "502" is about the first hops (`web` to `orders-api`), while "stuck in PENDING" is about the second half (queue, worker, inventory). A stack can have both at once.

### 4.3 The command kit

| Question | Command |
|---|---|
| Which services exist, are running, healthy, restarting? | `docker compose ps -a` (add `--format json` for scripts) |
| What did a service log recently? | `docker compose logs --since 10m --timestamps <service>`; `-f` to follow; `--tail 50` |
| What is happening right now, across the project? | `docker compose events` (container create, start, die, health_status, oom) |
| What is the container's state, exit code, restart count, health history? | `docker inspect <container> --format '{{json .State}}'`; `... .State.Health`; `... .State.OOMKilled`; `... .RestartCount` |
| What configuration did Compose really use? | `docker compose config`; `docker compose config --services` |
| What environment did the process get? | `docker compose exec <service> env` (or `docker inspect ... .Config.Env`) |
| Is it using too much memory or CPU? | `docker stats --no-stream` |
| What is in the database? | `docker compose exec postgres psql -U brewbase -d brewbase -c '...'` |
| What is in the queue? | RabbitMQ management API or `docker compose exec queue rabbitmqctl list_queues name messages` |
| Can I reach a service from inside the network? | `docker run --rm --network <project>_backend nicolaka/netshoot curl -sv http://orders-api:3000/readyz` |

Read logs with a clock in mind: `--timestamps` and `--since` let you line up events in different services ("the worker started failing at 09:31:04, and the queue health check failed at 09:31:02"). `docker compose events` is the tool for **sequences** (who died, who restarted, who went unhealthy and in what order), which logs scatter across services.

### 4.4 Four families of fault

Almost every incident in a Compose stack falls into one of four families. Recognising the family tells you which commands to run next.

**Configuration faults.** A value is wrong: a hostname (`rabbitmq` where the service is called `queue`), a variable name (the program reads `DB_HOST`, the file sets `DB_HOSTNAME`), a port, a password, a missing file. Signs: the service runs but logs resolution, connection or authentication errors; behaviour differs from what `docker compose config` implies. In the Brewbase stand-ins the switch `BAD_CONFIG_KEY` makes the database host come from the wrong variable, so the API tries `localhost` and fails to connect. Evidence: `docker compose exec <svc> env`, the logs of the **first** failing call, `docker compose config`.

**Dependency-ordering faults.** A service did not start, or started too early. Signs: a service missing from `ps` or in state `Created`; `up` reporting `dependency failed to start`; errors only during the first seconds after start. Cause: `depends_on` waits for a condition that never becomes true (an unhealthy dependency), or uses `service_started` where `service_healthy` was needed. Evidence: `docker compose ps -a`, the dependency's health log, `docker compose events`.

**Health-check faults.** The health status disagrees with reality (section 4.6). Signs: a working service reported `unhealthy` (blocking its dependants), or a broken service reported `healthy`.

**Resource faults.** The system is alive but starved or constrained: a database connection pool that is too small, memory growth until the kernel kills the process, a full disk, a host port already taken, a CPU limit. Signs: intermittent failures that depend on load, `Exited (137)` with `OOMKilled: true`, restarts that grow over time, errors under concurrency but not for a single request. In the stand-ins, `FAIL_DB_POOL_SIZE` limits how many requests may use the database at once and drops the extra connections (a proxy then reports 502), `ORDERS_MEMORY_LEAK` makes `orders-api` keep memory for every order, and `INVENTORY_LATENCY_MS` slows reservations. Evidence: logs, `docker stats`, `inspect` (`OOMKilled`, `RestartCount`), and **reproducing with concurrency** (a single `curl` will not show a pool problem).

### 4.5 From symptom to first suspects

| Symptom | First suspects, in order | First command |
|---|---|---|
| `web` returns **502** to every request | `orders-api` not running or unhealthy; wrong upstream name or port in the nginx config | `docker compose ps -a`; `docker compose logs web` |
| `502` only **sometimes**, more under load | `orders-api` dropping connections (pool exhausted), restarting (crash, OOM), slow responses past the proxy timeout | `docker compose logs --since 5m orders-api`; `docker inspect ... RestartCount, OOMKilled` |
| Order accepted (`201`) but stays **PENDING** | `worker` not running; queue host or credentials wrong; `inventory-api` unavailable; worker crashing | `docker compose ps -a`; `docker compose logs worker` |
| One service **missing** from `ps` | It is waiting for an unhealthy dependency, or its dependency job failed | `docker compose ps -a`; dependency's health log |
| `500` from `orders-api` on create | Database host, password or schema wrong (stale volume); migration did not run | `docker compose logs orders-api`; `migrate` logs |
| Everything `healthy` but behaviour wrong | The checks are too weak; a switch such as a failure-injection variable is set | `docker compose config`; `exec env` |
| `unhealthy` but the service works | The check uses the wrong port or path, or a tool that is not in the image | `docker inspect ... .State.Health` (it records the check's output) |
| `address already in use` / port allocated error at start | Another process (or an old stack) uses the host port | `ss -ltnp`; `docker ps` for a second copy of the stack |
| Container restarts repeatedly | Application crash, failing command, or OOM kill | `docker compose logs`; exit code; `docker inspect` |
| Behaviour from "yesterday's" schema or data after a code change | A stale named volume keeps the old database; init scripts and password variables only apply to an empty data directory | `docker volume ls`; `docker compose down -v` on a test stack (never on data you need) |

### 4.6 Health checks that lie

A health check is evidence, and evidence can be wrong in both directions.

**False unhealthy** (the service works, the check says it does not):

- **Wrong port or path.** The check calls port 3000 but the service listens on 5000, or `/health` where the route is `/healthz`.
- **A tool that is not in the image.** `curl` is missing from slim and distroless images, so the check fails with "executable file not found" every time. The log of the check (in `docker inspect ... .State.Health.Log`) says so.
- **`localhost` resolving to IPv6 `::1`** while the service listens only on IPv4, so the check cannot connect. Using `127.0.0.1` avoids the question.
- **Timing too tight.** `timeout` shorter than a real response under load, or `start_period` shorter than start-up time, so a slow start counts as failure.
- **Wrong shell form.** `CMD-SHELL` needs a shell in the image; `CMD` does not. A distroless image has no `/bin/sh`.

**False healthy** (the check passes, the service cannot do its job):

- **A check that cannot fail** (`true`, or a TCP connect to a port that something else holds open).
- **Liveness instead of readiness.** `/healthz` says the process is alive; it says nothing about the database connection. For `depends_on` you need readiness.
- **Checking the wrong thing.** The `web` container is healthy because nginx serves its own `/healthz`, while every proxied request fails because `orders-api` is down. Health is per container; end-to-end behaviour needs an end-to-end test.
- **A healthy container with injected faults.** `DROP_READINESS` in the stand-ins makes `/readyz` return 503 while `/healthz` still returns 200, mimicking a service that is up but not ready.

Method: **run the check yourself**. `docker compose exec <service> <the test command>` shows its exit code and output exactly as Docker sees them; compare with `docker inspect --format '{{json .State.Health}}'`.

### 4.7 Port conflicts and stale volumes

**Port conflicts.** `Bind for 0.0.0.0:8080 failed: port is already allocated` or `address already in use` means a process on the host (or another container, or an earlier copy of the stack under a different project name) already owns the host port. `ss -ltnp | grep 8080` names the process; `docker ps --format '{{.Names}} {{.Ports}}'` shows containers publishing it. Fix by stopping the other owner or changing the **host** side of the mapping; the container side rarely needs to change. The same collision explains "my stack started yesterday and fails today": a leftover container from another project took the port.

**Stale volumes.** A named volume outlives containers, so after a code or schema change an old volume can contain an old database. Symptoms: `column "x" does not exist`; a seed script that "did not run"; a password that "does not work" after you changed it (lesson C12-L12 explains why: PostgreSQL initialises only an empty data directory). Diagnose with `docker volume ls`, `docker compose exec postgres psql ... '\d orders'`, and the project's volume names (`<project>_pgdata`). Fix with a proper migration for data you must keep; for a throwaway stack, `docker compose down -v` is the right reset. Always say which one you are doing, because the same command deletes real data in a shared stack.

### 4.8 Memory pressure and `docker stats`

A container that keeps allocating memory is eventually killed by the kernel's out-of-memory (OOM) killer, either because the **host** runs out or because the container reached its own **limit** (`mem_limit` in Compose, `--memory` with `docker run`). The process dies with signal 9, so the exit code is **137**, and `docker inspect` shows `"OOMKilled": true`. A restart policy then brings it back, and the cycle repeats; users see short bursts of 502 each time the API restarts.

```bash
docker stats --no-stream
docker inspect brewbase-orders-api-1 --format 'oom={{.State.OOMKilled}} exit={{.State.ExitCode}} restarts={{.RestartCount}}'
```

`docker stats` columns: `MEM USAGE / LIMIT` and `MEM %` show consumption against the limit; if you sample twice a few minutes apart under steady load and usage only climbs, you are looking at a leak or unbounded cache. Compare **trends**, not single numbers: a container at 70 percent of its limit that stays there is fine; one that climbs steadily is not. In the stand-ins `ORDERS_MEMORY_LEAK` keeps one mebibyte per order created (a design of the stand-in, so you can watch the effect without depending on a real bug); any number you observe from it depends on your machine.

Remedies in order: confirm it is the application (compare usage with and without load), set a memory limit so one container cannot starve the host, fix the leak, and alert on restarts and memory trend (C25).

### 4.9 Writing the incident note

A fix without a written account is half a fix, because the next engineer meets the same symptom with no memory of this one. A good note is short, factual and blameless (it describes the system and the decisions, not whose fault it was). Use this structure:

| Section | Content |
|---|---|
| **Symptom** | What users saw, since when, how to reproduce it. Include what did **not** fail. |
| **Timeline** | Time-ordered steps: what you checked, the evidence, what you concluded. Include wrong turns briefly: they teach. |
| **Cause(s)** | One line per fault: component, setting, mechanism ("worker `QUEUE_HOST` was `rabbitmq`; the service is `queue`; the name did not resolve; no messages were consumed"). Distinguish the **trigger** (what changed) from **contributing factors** (why it was not caught). |
| **Fix** | The change and how you verified it (the command and its output). |
| **Prevention** | For each cause, a control that would catch it earlier: a smoke test, a stricter health check, an alert, a review rule, removing the dangerous option. |

Prevention items must be concrete and owned ("add an order smoke test to CI: owner, date"), or they are wishes. Keep the note in the repository next to the Compose file so that it is found.

## 5. Architecture and working principles

### 5.1 The request path as a map

```mermaid
%% C12-D12 Brewbase request path for troubleshooting
%% Used in: C12-L15. Alt text: A sequence diagram of one order passing from the browser through web, orders-api, PostgreSQL and the queue, then from the worker through inventory-api back to PostgreSQL, with notes showing the symptom each hop produces when it fails (502 at web, 503 from readiness, PENDING forever, REJECTED).
sequenceDiagram
    autonumber
    participant B as Browser
    participant W as web (nginx)
    participant O as orders-api
    participant P as PostgreSQL
    participant Q as queue (RabbitMQ)
    participant K as worker
    participant I as inventory-api
    B->>W: POST /api/orders
    Note over W: upstream closed or unreachable gives 502
    W->>O: POST /orders
    Note over O: pool exhausted or crash: connection dropped
    O->>P: INSERT order (PENDING)
    Note over P: wrong host or password: 500 from orders-api
    O->>Q: publish order-processing message
    Note over Q: wrong host or credentials: order created but no message
    O-->>W: 201 id, PENDING
    W-->>B: 201 id, PENDING
    K->>Q: get next message
    Note over K: wrong queue host: worker loops on errors, PENDING forever
    K->>I: POST /reservations
    Note over I: unready or slow: worker waits or fails
    I-->>K: 200 reserved (or 409)
    K->>P: UPDATE order CONFIRMED (or REJECTED)
    loop every 500 ms
        B->>W: GET /api/orders/id
        W->>O: GET /orders/id
        O->>P: SELECT status
        O-->>B: status through web
    end
```

*Figure C12-D12. The Brewbase request path, with the symptom that each failing hop produces.*

How to read it:

1. Steps 1 to 2: the browser's `POST` reaches `web`, which proxies to `orders-api`. If `orders-api` is unreachable or closes the connection, nginx answers 502 and nothing below runs.
2. Steps 3 to 4: `orders-api` writes the order (`PENDING`) and publishes the message. A bad database setting stops the flow here with an error; a bad queue setting leaves an order with no message.
3. Steps 5 to 6: the browser receives the `201` and the id. From here the user sees `PENDING`, so everything after this point is **invisible** to the user except through the status that comes back.
4. Steps 7 to 10: the worker consumes the message, reserves stock through `inventory-api` and updates the row. A worker that is not running, cannot reach the queue or crashes mid-way leaves the order `PENDING`.
5. The final loop: the page polls for the status through the same chain. Intermittent 502 can appear here too, because every poll crosses `web` and `orders-api`.

The unit of progress is the **hop**: always know the last hop for which you have positive evidence, and look at the next one.

*Alt text: A sequence diagram of one order passing from the browser through web, orders-api, PostgreSQL and the queue, then from the worker through inventory-api back to PostgreSQL, with notes showing the symptom each hop produces when it fails (502 at web, 503 from readiness, PENDING forever, REJECTED).*

### 5.2 An evidence table keeps you honest

Keep a small table while you work (on paper or in the incident note). It prevents repeating checks and makes the timeline trivial to write.

| Time | Hop | Command | Observation | Conclusion |
|---|---|---|---|---|
| 09:42 | user to web | `curl -i localhost:8080/api/orders` (POST) | 201 once, 502 twice in five tries | intermittent: look at `web` to `orders-api` |
| 09:45 | web to orders-api | `docker compose logs web --since 5m` | "upstream prematurely closed connection" | orders-api closes connections |
| 09:47 | orders-api | `docker compose logs orders-api --since 5m` | "database pool exhausted, dropping the connection" | pool limit under concurrency |

Each row answers: where was I, what did I run, what did I see, what do I now believe? When the table has no gaps between the symptom and the cause, you have found the cause; when it has a gap, you are guessing.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The worker that was never created.** After a Friday change that added a readiness switch to `inventory-api`, orders stay `PENDING`. The `worker` container does not appear in `docker compose ps`. `ps -a` shows it as `Created`; `docker compose up -d` reports a dependency failure: `inventory-api` is unhealthy. The service itself answers `/healthz` normally; its readiness endpoint returns 503 because of the injected setting. The cause is two steps away from the symptom: user sees `PENDING`, the worker is absent, the worker waits for `inventory-api`, `inventory-api` is not ready. Only following the chain finds it.

**Not the queue, the name.** The worker is running and healthy and still nothing is consumed. Its logs repeat a name resolution error for a host called `rabbitmq`. The service in the Compose file is named `queue`. The health check, which only looks at a heartbeat file written when the queue **answers**, has been failing for minutes but nobody looked, because `up` had returned. A correct hypothesis came from reading the log of the first failing call rather than the last line of output.

**502 under two browser tabs.** A tester says the page is fine when they use it alone and breaks when two people try at once. One request at a time always works. The `orders-api` logs show "pool exhausted" lines in pairs, matching the concurrency. The configuration limits the pool to one database connection at a time. The team's reproduction is `xargs -P4` firing four requests at once, which is what the lab's check script does; a single `curl` could never have shown it.

**The leak nobody saw.** `orders-api` restarts a few times a day, each time producing a handful of 502s. Nothing in the logs of the API mentions errors; the container simply starts again. `docker inspect` shows a restart count in the dozens and `OOMKilled: true`. `docker stats` over an afternoon shows memory climbing with every order. A memory limit, added earlier by someone careful, turned an eventual host-wide outage into a contained, visible, repeating failure: good design made the symptom diagnosable.

**The stale volume.** A developer renames a database column in a migration, rebuilds, and the API fails with `column "customer_id" does not exist`. The migration uses `CREATE TABLE IF NOT EXISTS`, so on the existing volume it did nothing. For the throwaway development database the right fix is `down -v`; the lasting fix is a versioned migration that alters existing tables.

## 7. Technical demonstration

Commands are for **Linux with Docker Engine and Compose v2**, using the healthy stack from C12-LAB13 (project name `brewbase`, folder `~/c12-lab13`). Outputs are **illustrative** (shape, not captured text) because the authoring machine had no Docker; names, times and numbers will differ. The faults shown here are **different from the four in the lab**, so this section does not give the lab away; they are injected with a small extra file, which is itself a good habit: failure experiments belong in a clearly named layer, never in the base file.

### 7.1 The baseline and the evidence commands

```bash
cd ~/c12-lab13
docker compose up -d --build
docker compose ps
docker compose logs --since 2m --timestamps worker | tail -3
docker compose events --since 2m &      # leave it printing; stop it later with: kill %1
```

```text
NAME                       SERVICE         STATUS                   PORTS
brewbase-orders-api-1      orders-api      Up 2 minutes (healthy)
brewbase-worker-1          worker          Up 2 minutes (healthy)
... (seven services, all healthy)
2026-11-16T09:30:01Z brewbase-worker-1  {"ts": "...", "role": "worker", "msg": "worker starting", ...}
```

Know what **healthy** looks like (every service up and healthy, the worker logging "worker starting" and then silence while the queue is empty) before you look at a sick one. Place a reference order and keep its output:

```bash
curl -s -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
sleep 2; curl -s localhost:8080/api/orders/1
```

```text
{"id": 1, "status": "PENDING"}
{"id": 1, "item": "latte", "qty": 1, "status": "CONFIRMED"}
```

### 7.2 Fault 1: a configuration key that is wrong

Create `faults.yaml` next to `compose.yaml`:

```yaml
services:
  orders-api:
    environment:
      BAD_CONFIG_KEY: "1"
```

```bash
docker compose -f compose.yaml -f faults.yaml up -d
curl -s -o /dev/null -w '%{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
docker compose -f compose.yaml -f faults.yaml logs --since 1m orders-api | tail -3
docker compose -f compose.yaml -f faults.yaml exec orders-api env | grep -E '^DB_'
```

```text
500
{"ts": "...", "role": "orders-api", "msg": "request failed", "error": "OperationalError('connection failed: connection to server at \"127.0.0.1\", port 5432 failed: Connection refused ...')"}
DB_HOST=postgres
DB_NAME=brewbase
DB_USER=brewbase
```

(The `-f` flags must be repeated on every command that should see the fault layer.) Reading the evidence: the order request fails with `500`, not `502`, so `web` is fine and `orders-api` is answering; the log shows it connecting to `127.0.0.1` (the container itself), although `exec env` shows `DB_HOST=postgres` is set. The program is not using the variable we think it is, a **configuration** fault: the process reads another key (`DB_HOSTNAME`). Note how the symptom (a 500) and the first suspect (the database is down) were both wrong; the database is healthy. Remove the fault with `docker compose up -d` (no `-f`: only the base file applies) and repeat the reference order.

### 7.3 Fault 2: a health check that lies

```yaml
# faults.yaml
services:
  inventory-api:
    healthcheck:
      test: ["CMD", "curl", "-f", "http://127.0.0.1:5000/readyz"]
      interval: 5s
      timeout: 3s
      retries: 3
```

```bash
docker compose -f compose.yaml -f faults.yaml up -d
sleep 25
docker compose -f compose.yaml -f faults.yaml ps -a
docker inspect brewbase-inventory-api-1 --format '{{json .State.Health.Log}}' | python3 -c 'import json,sys; print(json.load(sys.stdin)[-1]["Output"])'
docker compose -f compose.yaml -f faults.yaml exec inventory-api python -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:5000/readyz').status)"
```

```text
NAME                       SERVICE         STATUS
brewbase-inventory-api-1   inventory-api   Up 25 seconds (unhealthy)
OCI runtime exec failed: exec failed: unable to start container process: exec: "curl": executable file not found in $PATH
200
```

The service is **unhealthy** though the last command, run with a tool that exists in the image, proves `/readyz` returns 200. The health log says why: the check could not even start. If you recreate the whole stack from scratch with this file, the `worker` (which waits for a healthy `inventory-api`) would not be started, reproducing the "missing worker" symptom with a completely different cause from a failing service. Remove the fault the same way as before.

### 7.4 Fault 3: a port that is already taken

```bash
docker compose down
docker run -d --name squatter -p 8080:80 nginx:1.27-alpine
docker compose up -d
docker rm -f squatter
```

```text
Error response from daemon: ... Bind for 0.0.0.0:8080 failed: port is already allocated
```

(The squatter is started while the stack is **down**, so that it takes the port; if the stack were up, the squatter would fail to start instead.) `docker ps --format '{{.Names}} {{.Ports}}'` identifies the owner, and `ss -ltnp | grep 8080` shows the process for non-container owners. Recovery here is removing the squatter; in real life the equivalent is to change the host side of the mapping.

### 7.5 Fault 4: memory pressure

```yaml
# faults.yaml
services:
  orders-api:
    mem_limit: 128m
    restart: unless-stopped
    environment:
      ORDERS_MEMORY_LEAK: "1"
```

```bash
docker compose -f compose.yaml -f faults.yaml up -d
for i in $(seq 1 150); do
  curl -s -o /dev/null -w '%{http_code} ' -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
done; echo
docker stats --no-stream brewbase-orders-api-1
docker inspect brewbase-orders-api-1 --format 'oom={{.State.OOMKilled}} exit={{.State.ExitCode}} restarts={{.RestartCount}}'
```

```text
201 201 201 ... 201 502 502 201 201 ... 
CONTAINER          NAME                    CPU %   MEM USAGE / LIMIT    MEM %
...                brewbase-orders-api-1   0.5%    60MiB / 128MiB       47%
oom=false exit=0 restarts=1   (restarts is the clue; the OOM flag may be reset after the restart)
```

The stand-in keeps one mebibyte for each order, so with a 128 MiB limit the container is killed after some tens of orders (the exact number depends on the baseline memory of the Python process on your machine, so this lesson does not state one). While it restarts the proxy returns `502`. The last command is a snapshot of the container as it is **now**: `restarts=1` records that one restart happened, while the `OOMKilled` flag describes the most recent exit and may already have been reset once the container is running again (the sample above shows that case). To catch the killing moment run `docker compose events` in another terminal while you send requests, and look for an `oom` or `die` event with `exitCode=137` for `orders-api`. A restart counter above zero on a service you did not restart is the headline clue.

Finally remove the fault layer (`docker compose up -d` without `-f faults.yaml`) and delete `faults.yaml` when you no longer need it.

### 7.6 A repeatable smoke test

One reference order after every change is the cheapest regression test. Save this as `smoke.sh` next to the Compose file:

```bash
#!/usr/bin/env bash
set -euo pipefail
base="${BASE_URL:-http://127.0.0.1:8080}"
id=$(curl -fsS -m 5 -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' "$base/api/orders" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
for _ in $(seq 1 20); do
  status=$(curl -fsS -m 5 "$base/api/orders/$id" | python3 -c 'import json,sys; print(json.load(sys.stdin)["status"])')
  [ "$status" = "CONFIRMED" ] && { echo "OK order $id CONFIRMED"; exit 0; }
  sleep 0.5
done
echo "FAIL order $id is still $status"; exit 1
```

`set -e` makes a failed `curl` (for example a 502) fail the script immediately, so a non-zero exit also tells you **which hop** failed first (the create or the status check). The check script of the lab extends the same idea with concurrency.

**Common errors in this section.**

- `service "orders-api" refers to undefined ...` in `faults.yaml`: the file must be merged with the base (`-f compose.yaml -f faults.yaml`); on its own it is incomplete.
- `docker compose logs` prints nothing: the service has not started (state `Created`) or you used the wrong project; check `docker compose ps -a` and the `-f` flags.
- The fault is still present after deleting `faults.yaml`: the container was not recreated; run `docker compose up -d`.
- `docker stats` says `no such container`: the container was recreated with a new name or id; use the service name via `docker compose ps -q <service>`.
- `Cannot connect to the Docker daemon`: Docker is not running or your user lacks permission; this is an environment problem, not a stack fault.

## 8. Hands-on lab

**C12-LAB15: Break the machine: orders stuck in PENDING** (tier: local-containers, free, about 60 to 90 minutes, broken start). Full instructions: `labs/LAB15_Break_The_Machine_Orders_Stuck_In_PENDING/README.md`.

Summary: a script starts the Brewbase stand-in stack from a Compose file that contains four hidden faults, drawn from the failure switches plus a mis-set queue hostname. The symptom report: orders never confirm, and the web page shows intermittent 502 errors. You reproduce the symptom, follow the request path service by service, keep an evidence trail, fix one fault at a time, and write an incident note (`incident.md`, with the sections Symptom, Timeline, Causes, Fix and Prevention). `check.sh` requires all services healthy, 20 orders placed four at a time to be accepted with HTTP 201 and reach `CONFIRMED` within 30 seconds, and a completed note. It **must fail** after `setup.sh` and pass after the fixes.

Quick start (Linux with Docker and Compose v2):

```bash
cd labs/LAB15_Break_The_Machine_Orders_Stuck_In_PENDING
bash setup.sh            # starts the broken stack in ~/c12-lab15 and prints the user report
bash check.sh            # FAIL lines until the stack is repaired and the note is written
```

`bash solution.sh` installs the healthy configuration and a sample incident note (use it only after a real attempt); `bash cleanup.sh` removes everything.

**Honest status.** The offline pieces were exercised on the authoring machine: the failure behaviours of the stand-in services (including the dropped connection under a one-slot pool), the lab's check logic against fake `docker` and `curl` commands, the Compose files with the linter, and `bash -n` on every script. The Docker and Compose commands have **not** been run, so the exact start-up behaviour of the seeded faults (for example, whether `docker compose up` reports the unhealthy dependency in the way the README expects) is unverified until the first real run.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it hurts | Better practice |
|---|---|---|
| Restarting everything first | Destroys logs and in-memory state that held the evidence; hides intermittent faults for a while | Read `ps -a`, logs and events **before** touching anything |
| Starting at the component you suspect | Confirmation bias; skips the hops that actually fail | Follow the request path from the symptom inwards |
| Changing several settings at once | You cannot tell which one mattered, or what you broke | One change, one re-test, one note |
| Reading only the last lines of a log | The first error is usually the cause; later lines are consequences | `--since` to the time of the first failure, read from there |
| Testing a concurrency problem with one request | A pool or race problem never appears | Reproduce with parallel requests (`xargs -P`) |
| Trusting `healthy` as proof | The check may be too weak (or too strict) | Run the end-to-end smoke test; run the check yourself |
| `docker compose up` "fixed it" and you do not know why | The fault may return; no learning | Write the cause down and add a test or alert |
| `down -v` as a universal reset | Deletes data and also the evidence of a stale-schema problem | Know what the volume holds; reset only throwaway stacks |
| Looking only at `docker compose logs` of running containers | An exited or never-created container has no running logs | `docker compose ps -a`, then `logs` of the exited one |
| Fixing the symptom (raising a timeout) | The cause remains | Ask which hop returned the first error |
| No timestamp discipline | Events cannot be lined up across services | Use `--timestamps` and `events` |
| Leaving failure switches in the base file | The next deployment ships the fault | Keep experiments in a separate, clearly named override |

**Debugging order for a degraded stack:** reproduce the symptom -> `docker compose ps -a` (what exists, what is unhealthy, what restarted?) -> `docker compose events` (order of events) -> logs from the first failing hop -> `inspect` (health log, exit code, restart count, OOM) -> configuration as Compose sees it (`config`) and as the process sees it (`exec env`) -> a targeted fix -> the smoke test.

## 10. Best practices

- Troubleshoot from the symptom along the request path; keep a table of time, hop, command, observation and conclusion.
- Make the stack observable before it breaks: structured logs with timestamps, readiness endpoints that exercise dependencies, health checks that use tools in the image, and a smoke test that places a real order.
- Keep one smoke test script and run it after every change; extend it to run concurrently for pool and race problems.
- Isolate failure experiments in separate files and project names; never leave failure-injection switches in the base configuration or in production.
- Set resource limits (memory at least) so that a leak becomes a visible, bounded restart instead of a host-wide failure; watch restart counts.
- Prefer `service_healthy` conditions and readiness checks to sleeps, and make applications retry their dependencies so that ordering faults degrade gracefully.
- Write blameless incident notes with concrete, owned prevention items, and keep them in the repository.
- Know what is destructive (`down -v`, `volume prune`, `docker rm -f` of stateful containers) and keep evidence (logs, `inspect` output) before using it.
- Learn the stack in a healthy state; you cannot see what is abnormal without a baseline.

## 11. Knowledge check

Answers are in `exercises/L15_answers.md`.

1. **(Multiple choice)** The web page shows 502 for about one request in four, and only when several people use it at once. Which hop and fault family is the most likely?
   a) the browser to `web`, a firewall fault  b) `web` to `orders-api`, a resource fault such as an exhausted connection pool  c) the worker to the queue, a configuration fault  d) PostgreSQL's data directory, a stale volume

2. **(Multiple choice)** `docker compose ps -a` shows the `worker` in state `Created`, never started. Which is the most plausible explanation?
   a) the worker crashed  b) the worker image is missing  c) a dependency it waits for (with `service_healthy`) never became healthy  d) the host ran out of disk

3. **(Conceptual)** Explain why "orders stay PENDING" can be caused by a service that is not even in the path of the `POST /orders` request, and name the two hops that are most worth checking first.

4. **(Scenario)** The `worker` log repeats `Name or service not known` for the host `rabbitmq`, while the queue service is called `queue` in the Compose file. Classify the fault, state the evidence you would collect before changing anything, and give the fix and one prevention measure.

5. **(Scenario)** The API container's health check is `["CMD", "curl", "-f", "http://localhost:3000/readyz"]`. The image is `python:3.12-slim`, and the service has `unhealthy` status although requests work. Say how you would prove that the check, and not the service, is wrong, and give two fixes.

6. **(Interpretation)** `docker inspect` on `orders-api` shows `RestartCount=14` and `ExitCode=137`, and `docker stats` samples taken ten minutes apart under steady load show memory use growing from 40 percent to 75 percent of the limit. What do you conclude, and what are your next two steps?

7. **(Scenario)** After a code change, the API fails with `column "customer_id" does not exist`, although the migration job reports success. Give the most likely cause and two different fixes, one for a throwaway development stack and one for a database whose data you must keep.

8. **(Practical)** Write the commands that (a) show the last five minutes of logs from `worker` and `inventory-api` with timestamps, (b) stream the project's container events, and (c) print the health check output history of the container `brewbase-inventory-api-1`.

9. **(Conceptual)** A colleague wants to fix a flaky stack by adding `restart: always` to every service and a ten second `sleep` before the API. Evaluate this plan: what does it hide, and what would you do instead?

10. **(Practical)** Draft the "Causes" and "Prevention" sections of an incident note for this case: the `worker` was not running because `inventory-api` was unready (an injected readiness switch), and orders were `PENDING` for two hours before anyone noticed.

## 12. Practical assignment

**Scenario.** On Monday morning Brewbase testers report that orders never confirm and the web page shows intermittent 502 errors. You are on call. The stack on the staging VM was left by the previous engineer.

**Requirements.** Complete **C12-LAB15** and in addition:

1. Restore service: `bash check.sh` prints PASS for every check, including 20 concurrent orders all accepted and `CONFIRMED`.
2. Keep an evidence table (time, hop, command, observation, conclusion) with at least eight rows that leads from the symptom to each of the four causes; include it in `incident.md` under "Timeline".
3. For each of the four faults: name the family (configuration, ordering, health check or resource), the service, the exact setting, the mechanism and the command output that proved it.
4. Make exactly one change at a time and record the result of the reproduction after each change; the Timeline shows the symptom changing as faults are removed.
5. Write the "Prevention" section with at least four concrete controls (for example: a smoke test in CI; failure switches only in a separate override; a restart-count alert; a rule that every `depends_on` target has a meaningful health check) and an owner role for each.
6. Add `smoke.sh` (section 7.6 or your own version) that fails when the first hop that breaks does, and run it before and after the repair.

Acceptance: all `check.sh` checks pass, the note is complete and the causes are supported by evidence (commands and outputs), and the Prevention items are concrete. Hints: `exercises/L15_hints.md`. Reference solution: `exercises/L15_solution.md`.

## 13. Lesson summary

- Troubleshoot from the **symptom** along the **request path**: browser, `web`, `orders-api`, PostgreSQL and queue, `worker`, `inventory-api`, PostgreSQL. Always know the last hop with positive evidence.
- Four fault families: configuration, dependency ordering, health checks and resources. Each has typical signs and a first command.
- The kit: `ps -a`, `logs --since --timestamps`, `events`, `inspect` (health log, exit code, restart count, OOM), `config`, `exec env`, `stats`.
- Health checks can lie in both directions: wrong port, missing tool and tight timing give false `unhealthy`; weak checks and liveness-only endpoints give false `healthy`. Run the check yourself.
- Intermittent failures usually depend on concurrency or resources: reproduce them with parallel requests, watch restart counts and memory trends.
- Keep failure experiments out of the base file; change one thing at a time; record evidence as you go.
- Write blameless incident notes: symptom, timeline, causes, fix, and concrete prevention with owners.

**Next:** module 6 turns to shipping the images you have been running: registries, tagging, pull limits, then size and security.

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the Compose and CLI reference pages for `logs`, `events`, `ps` and `inspect`, and the Docker Engine pages on resource constraints and restart policies. https://docs.docker.com/
- **iximiuz Labs** (Ivan Velichko): hands-on troubleshooting challenges and playgrounds for containers and Linux internals (freemium). https://labs.iximiuz.com/
