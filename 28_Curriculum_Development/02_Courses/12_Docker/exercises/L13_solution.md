# C12-L13 Run the whole Brewbase system with Compose: reference solution and marking notes

`labs/LAB13_Run_The_Whole_Brewbase_System_With_Compose/solution.sh` installs `files/solution_compose.yaml` as `compose.yaml` and starts the stack. The offline pieces were run on the authoring machine (the file linter on the reference solution passes all checks; the stand-in service logic was exercised against fake dependencies); the Docker and Compose commands were not executed.

## Reference design

| Service | Source | Networks | Waits for | Health check |
|---|---|---|---|---|
| `web` | `nginx:1.27-alpine`, config and page mounted read-only | edge | `orders-api` healthy | `wget -qO- http://127.0.0.1/healthz` |
| `orders-api` | build `./sim`, `ROLE=orders-api` | edge, backend | `migrate` completed; `cache`, `queue` healthy | `python -c` calling `/readyz` (checks database and cache) |
| `inventory-api` | build `./sim`, `ROLE=inventory-api` | backend | none | `python -c` calling `/readyz` |
| `worker` | build `./sim`, `ROLE=worker`, `restart: unless-stopped` | backend | `migrate` completed; `queue`, `inventory-api` healthy | heartbeat file younger than 30 s |
| `migrate` | build `./sim`, `ROLE=migrate`, `restart: "no"` | backend | `postgres` healthy | none (it exits) |
| `postgres` | `postgres:17`, volume `pgdata` | backend | none | `pg_isready -U brewbase -d brewbase` |
| `cache` | `valkey/valkey:8` | backend | none | `valkey-cli ping` |
| `queue` | `rabbitmq:4-management`, volume `mqdata` | backend | none | `rabbitmq-diagnostics -q ping`, `start_period: 30s` |

Only `web` publishes a port (`8080:80`). The file begins with `name: brewbase` and has no `version:` key; see `files/solution_compose.yaml` in the lab folder for the complete text.

## Why the checks are trustworthy (model `HEALTH.md` lines)

- `postgres`: `pg_isready` succeeds only when the server accepts connections for that database, which is what `migrate` needs.
- `cache`: `valkey-cli ping` returns `PONG` only if the server answers commands.
- `queue`: `rabbitmq-diagnostics ping` confirms the broker node is up; a long `start_period` avoids false failures while it boots.
- `orders-api`: `/readyz` opens a database connection and pings the cache, so "healthy" means "can serve orders", not merely "process running".
- `inventory-api`: `/readyz` returns 200 unless readiness is withdrawn; it has no dependencies of its own.
- `worker`: no port exists; the heartbeat file is touched after every successful poll of the queue, so a stale file means the worker cannot talk to the queue.
- `web`: `/healthz` is served by nginx itself; it proves the proxy is up, while end-to-end behaviour is covered by `orders-api` health, which `web` waits for.

## Persistence demonstration (expected shape)

```text
$ curl -s -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
{"id": 1, "status": "PENDING"}
$ docker compose down && docker compose up -d
$ curl -s localhost:8080/api/orders/1
{"id": 1, "item": "latte", "qty": 1, "status": "CONFIRMED"}
$ docker compose down -v && docker compose up -d
$ curl -s localhost:8080/api/orders/1
{"error": "no such order"}
```

This output is illustrative. The second step shows that `pgdata` survived `down`; the third that `down -v` removed it.

## Migration of the v1 file (changes to list)

Removed `version`, `links`, `container_name`; added `name: brewbase`, `POSTGRES_PASSWORD` for `db`, health checks for `api` and `db`, and `condition: service_healthy` for `web` and `api`; the command changes from `docker-compose up` to `docker compose up -d`; scripts that used `brew_api` use `docker compose exec api`.

## Marking notes

| Criterion | Marks |
|---|---|
| Valid file: no `version`, `name` set, no `container_name`, lint and `docker compose config -q` pass | 2 |
| All services present, correct networks and volumes, only `web` publishes a port | 2 |
| Meaningful health checks using tools that exist in each image, with `HEALTH.md` reasons | 3 |
| Start-up ordered with conditions, including `service_completed_successfully` for `migrate`, and no sleeps | 2 |
| Order reaches CONFIRMED within 10 s and all long-running services healthy | 2 |
| Persistence and `down -v` demonstrated with output | 1 |
| v1 file migrated with the changes listed | 2 |

Common deductions: `CMD true` health checks, a `curl` check in an image without `curl`, passwords published to the host through unnecessary `ports`, `container_name` kept, a sleep loop in a `command`, and teardown with `down -v` presented as the normal teardown.
