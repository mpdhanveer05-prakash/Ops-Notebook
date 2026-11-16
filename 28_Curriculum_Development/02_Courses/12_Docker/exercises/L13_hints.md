# C12-L13 Run the whole Brewbase system with Compose: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Begin with the data tier and make it healthy on its own: `postgres`, `cache` and `queue`, each with its health check and, for PostgreSQL and RabbitMQ, a named volume. Run `docker compose up -d postgres cache queue` and check `docker compose ps` until all three say `healthy`. Then add `migrate`, then the APIs and the worker, then `web`. A stack built in layers is easier to debug than one built all at once.
</details>

<details>
<summary>Hint 2: the four roles from one image</summary>

`orders-api`, `inventory-api`, `worker` and `migrate` use the same image built from `./sim`; the environment variable `ROLE` chooses what the program does. Use an extension field (`x-sim: &sim`) with `build` and `image`, and merge it with `<<: *sim`. The same trick works for the shared environment variables (`x-sim-env`).
</details>

<details>
<summary>Hint 3: health checks that exist</summary>

PostgreSQL: `["CMD-SHELL", "pg_isready -U brewbase -d brewbase"]`. Valkey: `["CMD", "valkey-cli", "ping"]`. RabbitMQ: `["CMD", "rabbitmq-diagnostics", "-q", "ping"]` with a long `start_period` (it is slow to start). The Python services have no `curl`: use `python -c` with `urllib.request.urlopen('http://127.0.0.1:<port>/readyz', timeout=2)`; the exit code of an uncaught exception is 1. The worker has no port; it writes `/tmp/heartbeat` and the check compares the file's age with the current time. `web` (nginx on Alpine) has `wget`.
</details>

<details>
<summary>Hint 4: the order of start-up</summary>

Write the chain as a list of sentences first: migrate waits for postgres (healthy); orders-api waits for migrate (completed successfully), cache and queue (healthy); worker waits for migrate, queue and inventory-api; web waits for orders-api (healthy). Then translate each sentence into `depends_on` with the right `condition`.
</details>

<details>
<summary>Hint 5: `docker compose up` hangs or reports a failed dependency</summary>

Run `docker compose ps -a`. A service stuck in `starting` is still being checked; an `unhealthy` one shows its reason in `docker inspect --format '{{json .State.Health}}' <container>`. For `migrate`, `docker compose logs migrate` shows why it exited. The usual causes are a mistyped variable name (`DB_HOST`), a password that differs between the database and its clients, or a health check that uses a tool the image lacks.
</details>

<details>
<summary>Hint 6: the order stays PENDING</summary>

The worker consumes messages from the queue, calls the inventory API and updates the order. `docker compose logs worker` shows errors such as a name that does not resolve (check `QUEUE_HOST`) or an authentication failure (the user and password must match `RABBITMQ_DEFAULT_USER` and `RABBITMQ_DEFAULT_PASS`).
</details>

<details>
<summary>Hint 7: persistence demonstration and the migrated file</summary>

Persistence: place an order, `docker compose down`, `docker compose up -d`, `curl localhost:8080/api/orders/1` still shows it; `docker compose down -v` followed by `up -d` starts with an empty database (the first order id is 1 again). Migration: remove `version`, `links` and `container_name`, add `name`, a password for the database, health checks, and `condition: service_healthy`; validate with the linter and `docker compose config -q`.
</details>
