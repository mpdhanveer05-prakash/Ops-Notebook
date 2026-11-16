# C12-LAB13 Run the whole Brewbase system with Compose

> Lesson: [C12-L13 Compose v2 fundamentals](../../lessons/L13_Compose_V2_Fundamentals_The_Brewbase_Stack_In_One_File.md) · Tier: `local-containers` · Cost: free · About 60 to 90 minutes · Status: draft, not yet run end to end

## Objective

Write one `compose.yaml` that runs all seven Brewbase components (`web`, `orders-api`, `inventory-api`, `worker`, `postgres`, `cache`, `queue`) plus a one-shot `migrate` job, with health-gated start-up and no `sleep` loops. Place an order through the web page and watch it go from PENDING to CONFIRMED.

## Environment and cost

Ubuntu Server 24.04 (VM, WSL2 or native) with Docker Engine, the Compose v2 plugin and Buildx. About 2 GB of free RAM. Public images only (`nginx`, `python`, `postgres`, `valkey`, `rabbitmq`) and one `pip install` of `psycopg` during the build. No accounts, no secrets (the passwords in the lab are throwaway values for a localhost-only stack). Docker Hub's anonymous pull limit applies; sign in with a free account if you hit it.

## Prerequisites

C12-L06 to C12-L12 (images, networks, volumes) and sections 1 to 7 of C12-L13.

## Tools and versions

`docker version` and `docker compose version` (record both), `curl`, `python3`. The Brewbase reference application is a specification, so `sim/` holds **stand-in services** (one Python file, four roles) that follow its request flow: order in, PostgreSQL row, queue message, worker, inventory reservation, status `CONFIRMED`. They are not the real Brewbase code.

## What you will build

```text
~/c12-lab13/
  sim/            Dockerfile + brewbase_sim.py (given)
  web/            nginx.conf + index.html (given)
  compose_lint.py offline checks (given)
  compose.yaml    YOU WRITE THIS
```

Networks: `edge` (web, orders-api) and `backend` (everything except web). Volumes: `pgdata`, `mqdata`. Only `web` publishes a port (8080).

## Steps

1. Prepare the folder.
   ```bash
   bash setup.sh
   cd ~/c12-lab13
   ```
2. Write `compose.yaml` (replace the skeleton). Requirements:
   - top-level `name: brewbase`, no `version:` key;
   - services `web` (image `nginx:1.27-alpine`, mounts `web/nginx.conf` as `/etc/nginx/conf.d/default.conf` and `web/index.html` as `/usr/share/nginx/html/index.html`, both read-only, publishes `8080:80`), `orders-api`, `inventory-api`, `worker`, `migrate` (all built from `./sim`, selected by the environment variable `ROLE`), `postgres:17`, `valkey/valkey:8` as `cache`, `rabbitmq:4-management` as `queue`;
   - configuration variables read by the stand-ins: `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `CACHE_HOST`, `QUEUE_HOST`, `QUEUE_USER`, `QUEUE_PASSWORD`, `INVENTORY_URL`; PostgreSQL needs `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`; RabbitMQ needs `RABBITMQ_DEFAULT_USER` and `RABBITMQ_DEFAULT_PASS`;
   - a health check on every long-running service (`pg_isready`, `valkey-cli ping`, `rabbitmq-diagnostics -q ping`, and for the Python services a one-line `python -c` that calls `/readyz`; the worker writes `/tmp/heartbeat` each loop);
   - start-up order with `depends_on` conditions: `migrate` waits for `postgres` healthy; `orders-api` waits for `migrate` completed successfully and for `cache` and `queue` healthy; `worker` waits for `migrate`, `queue` and `inventory-api`; `web` waits for `orders-api` healthy;
   - named volumes for PostgreSQL (`/var/lib/postgresql/data`) and RabbitMQ (`/var/lib/rabbitmq`).
3. Check the file before running it.
   ```bash
   python3 compose_lint.py compose.yaml --expect-services web,orders-api,inventory-api,worker,postgres,cache,queue
   docker compose config -q && echo "config ok"
   ```
4. Start the stack and wait for health.
   ```bash
   docker compose up -d --build
   docker compose ps
   ```
   Expected (names and times vary): seven services `running` with `(healthy)` after about a minute; `docker compose ps -a` also lists `migrate` as `exited (0)`.
5. Place an order in the browser at `http://localhost:8080` (button "Order one latte") or with curl.
   ```bash
   curl -s -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
   curl -s localhost:8080/api/orders/1
   ```
   Expected: `{"id": 1, "status": "PENDING"}` and shortly after `"status": "CONFIRMED"`.
6. Operate it: `docker compose logs -f worker`, `docker compose exec postgres psql -U brewbase -c 'select * from orders'`, `docker compose restart worker`.
7. Tear it down twice: `docker compose down` (data stays) then `docker compose up -d` (the order is still there), and finally `docker compose down -v` (data deleted).

## Validation

```bash
bash check.sh
```

It runs the offline lint, `docker compose config -q`, verifies at least seven running services all report `healthy`, that `migrate` exited with code 0, and that a new order reaches `CONFIRMED` within 10 seconds. Output is `PASS ...` or `FAIL ...` lines and the exit code is non-zero if any check fails.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `docker: 'compose' is not a docker command` | Compose v2 plugin missing | Install `docker-compose-plugin`; do not install the old `docker-compose` v1 |
| `service "x" depends on undefined service` | Typo in a service name | `docker compose config` names the line |
| `orders-api` stays `starting` then `unhealthy` | PostgreSQL password mismatch between `postgres` and the API | Use the same value in `DB_PASSWORD` and `POSTGRES_PASSWORD`; if you changed it after the first run: `docker compose down -v` |
| `Bind for 0.0.0.0:8080 failed: port is already allocated` | Another program uses 8080 | Change the left side of `8080:80` and set `BASE_URL` for `check.sh` |
| Pull error `toomanyrequests` | Anonymous Docker Hub limit | `docker login` with a free account, then retry |
| `up --wait` reports the migrate container exited | Behaviour differs between Compose versions for finished one-shot jobs | Use `up -d` and watch `docker compose ps -a` |

## Cleanup

```bash
bash cleanup.sh
```

Removes the stack, its volumes, the `brewbase-sim:lab` image and `~/c12-lab13`.

## Stretch goals

- Add `restart: unless-stopped` to the APIs and kill one container to see the stack recover.
- Run `docker compose config --services` and `docker compose config --volumes` and explain the output.
- Take the old `docker-compose` v1 file given in section 7.4 of the lesson and migrate it.
