---
id: C12-L13
course: C12
module: C12-M5
title: Compose v2 fundamentals - the Brewbase stack in one file
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C12-L12, C12-L08]
environment: local-containers
cost: "Free. Docker Engine with the Compose v2 plugin and public images; about 2 GB of RAM; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 and Buildx plugins", "curl", "Python 3 (for the offline file checker)"]
diagrams: [C12-D11]
labs: [C12-LAB13]
deprecations: [DEP-29, DEP-25]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Compose v2 fundamentals - the Brewbase stack in one file

## 1. Lesson introduction

To start Brewbase on a new laptop, a developer needs seven things running in the right order: a PostgreSQL database, a Valkey cache, a RabbitMQ queue, the `orders-api`, the `inventory-api`, the `worker` and the `web` front end. The README currently lists twenty-two `docker run` commands. Someone always forgets the network, someone starts the API before the database accepts connections, and a `sleep 30` somewhere in a script "fixes" the ordering until the day the laptop is slow.

**Docker Compose** replaces that README with one file. You describe the services, the networks they share, the volumes they keep and the conditions under which each may start; `docker compose up` creates it all, and `docker compose down` removes it. The file lives in the repository, is reviewed like code, and is the same file everyone runs.

In this lesson you write the Brewbase stack as a Compose file: seven services plus a one-shot migration job, health checks that mean something, start-up order based on those checks instead of sleeps, and the commands to operate and tear it down. You also learn why older tutorials that begin `version: "3"` and run `docker-compose` are out of date, and how to migrate them.

**The problem this lesson solves:** starting and stopping a multi-container application reproducibly, in the right order, with one command and one reviewed file, instead of a list of manual steps and timing guesses.

## 2. Prerequisites

- [C12-L12](L12_Volumes_Bind_Mounts_And_Tmpfs_Keeping_Data_And_Configuration.md): named volumes and persistence. [C12-L11](L11_Container_Networking_Port_Publishing_And_Service_Discovery.md) (networks and service names) is assumed.
- [C12-L08](L08_Layer_Caching_And_Multi_Stage_Builds_For_A_NET_API.md): building images from a Dockerfile (Compose calls `docker build` through BuildKit).
- YAML basics: mappings, lists, indentation with spaces, quoting strings such as `"8080:80"`. (C06 introduces YAML syntax.)
- A Linux machine with Docker Engine and the Compose v2 plugin (`docker compose version` prints a version).

**Self-check:**

1. In YAML, what is the difference between `ports: ["8080:80"]` and `ports: [8080:80]`? (Some YAML parsers read unquoted values such as `22:22` as a base-60 number, so port mappings are quoted as a rule.)
2. What does `docker build -t x ./dir` do with `./dir`? (It sends that directory as the build context and uses the Dockerfile inside it.)
3. How do two containers on one user-defined network address each other? (By name, using Docker's embedded DNS.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write a `compose.yaml` for seven services with networks, named volumes, environment configuration and health checks.
2. Order start-up with `depends_on` conditions (`service_healthy`, `service_completed_successfully`) instead of sleep loops.
3. Operate a stack with `docker compose up`, `ps`, `logs`, `exec`, `restart` and `down`, including volume removal.
4. Explain why the `version` key and the `docker-compose` v1 binary are obsolete, and migrate an old file.

## 4. Conceptual explanation

### 4.1 What Compose is, and what changed

Compose reads a YAML file and turns it into Docker objects: containers, networks and volumes. It does nothing the Docker CLI cannot do; it records the combination of commands and options so that it can be repeated.

Three facts about the current state of Compose matter, because tutorials still teach the old one.

- **The Compose Specification.** The file format is an open specification. A file is called `compose.yaml` (or `compose.yml`). The older names `docker-compose.yaml` and `docker-compose.yml` are still accepted for compatibility, but new projects use `compose.yaml`.
- **No `version:` key.** Old files began with `version: "2"` or `version: "3.8"`. The Compose Specification does not use it: the current tool ignores the key and prints a warning that it is obsolete. Do not write it, and delete it when you meet it.
- **`docker compose`, not `docker-compose`.** Compose v1 was a separate Python program called `docker-compose` (with a hyphen). It was retired in 2023 and no longer receives updates. Compose v2 is a plugin to the Docker CLI, written in Go, invoked as `docker compose` (with a space). Installing `docker-compose` from an old package or `pip` today gives you unmaintained software. If a tutorial says `docker-compose up`, read it as `docker compose up`.

One visible difference between the two: v1 named containers `project_service_1` (underscores), v2 names them `project-service-1` (hyphens). Scripts that call containers by their generated names need updating; scripts should use `docker compose exec <service>` instead.

### 4.2 The anatomy of a Compose file

```yaml
name: brewbase            # optional: the project name (see 4.9)

services:                 # required: the containers
  web: { ... }
  orders-api: { ... }

networks:                 # optional: custom networks
  edge:
  backend:

volumes:                  # optional: named volumes
  pgdata:

configs:                  # optional: non-secret files given to services
secrets:                  # optional: secret files (lesson C12-L14)
```

Top-level keys other than `services`, `networks`, `volumes`, `configs`, `secrets`, `name` and `include` must start with `x-` (extension fields). They are ignored by Compose and are used to hold YAML anchors that avoid repetition; the reference solution uses `x-sim` and `x-sim-env` this way.

### 4.3 Service basics

Each key under `services:` is a **service**: a definition from which Compose creates one or more containers. Frequently used attributes:

| Attribute | Meaning |
|---|---|
| `image` | Image to run (`postgres:17`). Pin a tag; avoid `latest`. |
| `build` | Build the image from a context directory (`build: ./sim`), or a mapping with `context`, `dockerfile`, `args`, `target`. With both `build` and `image`, the build result is tagged with the `image` name. |
| `ports` | Publish ports: `"8080:80"`, `"127.0.0.1:5432:5432"`. Quote them. |
| `environment` | Variables as a mapping (`KEY: value`) or list (`- KEY=value`). |
| `env_file` | Read variables from a file (`.env`-style lines). |
| `command`, `entrypoint` | Override the image's `CMD` and `ENTRYPOINT`; use the list form to avoid shell quoting surprises. |
| `volumes` | Mounts: named volumes, bind mounts (relative paths start with `./`), read-only with `:ro`. |
| `networks` | Which networks to join. Without it, the service joins the project's `default` network. |
| `restart` | Policy: `"no"` (default), `always`, `on-failure`, `unless-stopped`. |
| `healthcheck`, `depends_on` | Sections 4.6 to 4.8. |

`image` and `build` answer "where does the image come from?". A service with only `image` is pulled; a service with `build` is built from your sources. Compose builds with BuildKit (lesson C12-L09), so layer caching applies.

**Variables and secrets.** `environment` values are visible in `docker compose config`, in `docker inspect` and in process listings. That is acceptable for the throwaway passwords in our lab stack and not acceptable for real credentials; lesson C12-L14 introduces Compose secrets. Variables written as `${NAME}` inside the Compose file are replaced by Compose **before** the containers see them, from the shell environment or a `.env` file; a literal dollar sign is written `$$`.

### 4.4 Networks

When you run a project, Compose creates a **default network** named `<project>_default` and attaches every service to it unless told otherwise. Services reach each other by **service name** (`postgres`, `queue`) through the embedded DNS you studied in lesson C12-L11. This is why the stack needs no IP addresses and no `links`.

You declare additional networks when you want isolation. In Brewbase the web tier and the API share an `edge` network; the data services and the worker live on `backend`; the API joins both, and so is the only bridge between the browser-facing tier and the data. Only services that publish `ports` are reachable from the host, and only `web` does:

```yaml
services:
  web:
    networks: [edge]
  orders-api:
    networks: [edge, backend]
  postgres:
    networks: [backend]
networks:
  edge:
  backend:
```

A service can be given extra names on a network with `networks: { backend: { aliases: [db] } }`.

### 4.5 Named volumes

Volumes work as in lesson C12-L12: declare them at top level and mount them in services.

```yaml
services:
  postgres:
    volumes:
      - pgdata:/var/lib/postgresql/data
volumes:
  pgdata:
```

Compose prefixes the name with the project name (`brewbase_pgdata`), so two projects on one host do not share data by accident. Removing the stack with `docker compose down` **keeps** the volumes; `docker compose down -v` deletes them.

### 4.6 Health checks

A container being **running** says that its main process exists. It does not say that the process can serve requests: PostgreSQL takes seconds to start accepting connections, and an API may be running while it waits for a database. A **health check** is a command that Docker runs inside the container at intervals; its exit status decides the container's health.

```yaml
healthcheck:
  test: ["CMD-SHELL", "pg_isready -U brewbase -d brewbase"]
  interval: 5s
  timeout: 3s
  retries: 10
  start_period: 10s
```

| Field | Meaning |
|---|---|
| `test` | `["CMD", "prog", "arg"]` runs a program directly; `["CMD-SHELL", "string"]` runs it through the container's shell; `["NONE"]` disables an inherited check. Exit 0 means healthy, 1 unhealthy. |
| `interval` | Time between checks (default 30 s). |
| `timeout` | A check that runs longer counts as a failure (default 30 s). |
| `retries` | Consecutive failures before the status becomes `unhealthy` (default 3). |
| `start_period` | Initial grace time during which failures are not counted towards `retries`; a success ends it. |

The status is `starting`, `healthy` or `unhealthy`; `docker compose ps` and `docker inspect --format '{{json .State.Health}}'` show it, including the output of recent checks.

Three rules make health checks useful.

1. **Check what the dependants need.** `pg_isready` proves PostgreSQL accepts connections. For an API, call its readiness endpoint (`/readyz`), which exercises its own dependencies, not just `/healthz`, which only says the process is alive.
2. **The tool must exist in the image.** A check that runs `curl` in an image without `curl` always fails, and the service never becomes healthy. Slim and distroless images often contain neither `curl` nor `wget`; use a language one-liner (`python -c`, `node -e`), a tool the image does have (`pg_isready`, `valkey-cli ping`, `rabbitmq-diagnostics`) or a small built-in health subcommand.
3. **A health check is not monitoring.** It lets Compose and Docker decide about start-up order and status. It does not restart a container (Compose does not act on `unhealthy` by itself) and it does not alert anyone.

### 4.7 Start-up order with `depends_on`

By default Compose starts services in dependency order, but "started" means the container process was launched, not that it is ready. `depends_on` takes a **condition** per dependency:

```yaml
depends_on:
  postgres:
    condition: service_healthy
  migrate:
    condition: service_completed_successfully
  cache:
    condition: service_started        # the default when you write a plain list
```

| Condition | Compose waits until |
|---|---|
| `service_started` | the dependency's container has been started |
| `service_healthy` | the dependency's health check reports `healthy` (the dependency must define one) |
| `service_completed_successfully` | the dependency has run to completion and exited with code 0 (for one-shot jobs) |

This replaces sleep loops (`sleep 30 && start-api`) and wait-for-it scripts at the stack level: the file states what each service needs, and the number of seconds adapts to the machine.

Two limits keep you honest. First, `depends_on` controls **start-up** only. If the database restarts at 3 a.m., Compose does not stop and restart the API; the application must reconnect by itself, with retries and back-off (lesson C26 treats resilience). Second, a service waiting on a condition that never becomes true blocks `up`: if a dependency stays `unhealthy`, the dependants are never created, which is a classic "why is my worker missing?" case (lesson C12-L15).

### 4.8 One-off jobs: the migration pattern

Database schema changes should run once, before the API takes traffic, not inside every API replica. Compose models this as a service that runs and exits: the `migrate` service uses the same image as the API with a different role, has `restart: "no"`, depends on `postgres` being healthy, and the API in turn depends on `migrate` with `service_completed_successfully`. If the migration fails (non-zero exit), the API never starts and the failure is visible in `docker compose ps -a` and `docker compose logs migrate`. The migration must be **idempotent**, written so that running it again on an up-to-date database changes nothing (`CREATE TABLE IF NOT EXISTS`), because `docker compose up` runs it each time.

### 4.9 Project names and resource naming

Every Compose project has a **project name**. By default it is the name of the directory that holds the Compose file; you can set it with the top-level `name:` key, the `-p` option or the `COMPOSE_PROJECT_NAME` variable (the option wins over the variable, and both win over the file). Compose uses it to name and find the objects of the stack:

| Object | Name pattern | Example |
|---|---|---|
| Container | `<project>-<service>-<index>` | `brewbase-orders-api-1` |
| Network | `<project>_<network>` | `brewbase_backend`, `brewbase_default` |
| Volume | `<project>_<volume>` | `brewbase_pgdata` |
| Labels | `com.docker.compose.project`, `com.docker.compose.service` | used by `docker compose ps` |

Avoid `container_name:`. It gives a container a fixed name, which defeats the project scoping, prevents running the same stack twice (for example a dev and a test copy with different project names) and breaks `docker compose up --scale`.

Different project names give you isolation for free: `docker compose -p brewbase-test up -d` starts a second, independent copy of the same file with its own network and volumes.

### 4.10 The daily commands

| Command | Does |
|---|---|
| `docker compose up -d` | Create and start everything in the background (create networks, volumes, containers). Only changed services are recreated. |
| `docker compose up -d --build` | Rebuild images for services with `build:` first. |
| `docker compose up -d --wait` | Wait until services are running (and healthy where a check exists) before returning; handy in scripts. Behaviour for finished one-shot jobs differs between versions, so check yours. |
| `docker compose ps` / `ps -a` | List the project's containers and their health; `-a` includes exited ones such as `migrate`. |
| `docker compose logs -f [service]` | Follow logs, all services or one. |
| `docker compose exec <service> <cmd>` | Run a command in a running service container. |
| `docker compose run --rm <service> <cmd>` | Start a new one-off container from a service's definition. |
| `docker compose restart [service]` | Restart containers without re-reading the file. |
| `docker compose stop` / `start` | Stop and start without removing. |
| `docker compose down` | Stop and remove containers and networks; **keep** named volumes. |
| `docker compose down -v` | Also remove the project's named volumes: **deletes data**. |
| `docker compose config` | Print the final, merged and interpolated configuration; `-q` only validates. |
| `docker compose pull` / `images` / `top` / `events` | Pull images; list images; show processes; watch events. |

Remember: a change to the file is applied by running `up -d` again; `restart` does not read the file.

## 5. Architecture and working principles

### 5.1 The Brewbase stack

```mermaid
%% C12-D11 Brewbase on Compose: services, networks and volumes
%% Used in: C12-L13. Alt text: The seven Brewbase services and the one-shot migrate job drawn inside two Compose networks, edge and backend; only web publishes a port to the host, postgres and queue each use a named volume, and arrows show which service waits for which health check or for the migrate job to finish.
flowchart LR
    user["Browser on the host: localhost:8080"] -->|"published port 8080:80"| web
    subgraph edge["network: edge"]
        web["web (nginx)"]
        oapi["orders-api"]
    end
    subgraph backend["network: backend"]
        oapi2["orders-api (second interface)"]
        inv["inventory-api"]
        wrk["worker"]
        mig["migrate (one-shot job)"]
        pg[("postgres")]
        cache[("cache (Valkey)")]
        q[("queue (RabbitMQ)")]
    end
    web -->|"/api/ proxied"| oapi
    oapi --- oapi2
    oapi2 --> pg
    oapi2 --> cache
    oapi2 --> q
    wrk --> q
    wrk --> inv
    wrk --> pg
    mig --> pg
    pg --- pgdata[["volume pgdata"]]
    q --- mqdata[["volume mqdata"]]
    web -. "waits: healthy" .-> oapi
    oapi -. "waits: completed successfully" .-> mig
    oapi -. "waits: healthy" .-> cache
    oapi -. "waits: healthy" .-> q
    wrk -. "waits: healthy" .-> inv
    mig -. "waits: healthy" .-> pg
    classDef job fill:#fef3c7,stroke:#92400e,color:#1c1917
    class mig job
```

*Figure C12-D11. The Brewbase stack on Compose: two networks, two named volumes, one published port, and the start-up dependencies (dotted).*

How to read it:

1. The browser reaches only `web`, through the one published port. Nothing else is reachable from the host.
2. `web` serves the page and proxies `/api/` to `orders-api` over the `edge` network. `orders-api` sits on both networks, so it can answer `web` and talk to the data services; `web` itself has no route to the database.
3. On `backend`, `orders-api` writes orders to PostgreSQL, uses the Valkey cache and publishes a message to RabbitMQ. The `worker` consumes the message, asks `inventory-api` to reserve stock and updates the order in PostgreSQL.
4. PostgreSQL and RabbitMQ keep their files in the named volumes `pgdata` and `mqdata`, so `docker compose down` does not lose them.
5. Start-up (dotted arrows): PostgreSQL becomes healthy, then `migrate` runs and exits successfully; the cache and queue become healthy; then `orders-api` starts and becomes healthy; then `web` starts. `inventory-api` becomes healthy before the `worker` starts.

*Alt text: The seven Brewbase services and the one-shot migrate job drawn inside two Compose networks, edge and backend; only web publishes a port to the host, postgres and queue each use a named volume, and arrows show which service waits for which health check or for the migrate job to finish.*

The lab's stand-ins implement exactly this flow with one small Python program playing the roles `orders-api`, `inventory-api`, `worker` and `migrate`, because the real Brewbase code is a separate deliverable. The Compose file does not care: it only sees images, ports, variables and health checks.

### 5.2 What `docker compose up` does

1. **Parse and merge** the file (and any override files, lesson C12-L14), interpolate variables, and validate against the specification.
2. **Plan** a dependency graph from `depends_on`, `networks`, `volumes` and shared build contexts.
3. **Create** the project's networks and volumes if they do not exist.
4. **Build** images for services with `build:` (or pull images that are missing).
5. **Create and start** containers in graph order, waiting for each condition. For a service that already exists, Compose compares a hash of its configuration with the running container's; if they match it leaves the container alone, otherwise it recreates it. That is why running `up -d` after editing the file only touches what changed.
6. Return, or with `--wait` return only when everything is running or healthy.

`docker compose down` reverses the order: it stops containers (sending `SIGTERM`, then `SIGKILL` after the stop timeout, as in lesson C12-L04), removes them and the networks, and removes volumes only with `-v`.

### 5.3 The configuration lives in three layers

Reading a Compose file, ask where each setting comes from:

| Layer | Examples | Visible in |
|---|---|---|
| The image | `CMD`, `EXPOSE`, `USER`, default `ENV`, its own `HEALTHCHECK` | `docker image inspect` |
| The Compose file | `environment`, `command`, `ports`, `healthcheck`, `depends_on` | `docker compose config` |
| The host environment | `${VARS}` from the shell or `.env` | `docker compose config` (after interpolation) |

A service's health check in the file **overrides** a `HEALTHCHECK` baked into the image. When a setting "does not take effect", find out which layer actually supplies the final value; `docker compose config` shows the Compose-level result and `docker inspect` shows the container's.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The sleep that aged badly.** A developer's start script runs `docker compose up -d`, then `sleep 20`, then seeds the database. It works on their laptop, fails on a colleague's older machine, and fails intermittently in CI where a cold image pull makes start-up slower. Replacing the sleep with health checks and `depends_on: condition: service_healthy` (and `up --wait` in the script) removes the guess: the script continues exactly when the database is ready.

**The health check that always passed.** A service defines `test: ["CMD", "true"]` "to make Compose happy". It reports `healthy` instantly, the dependants start, and they crash because the real service is still starting. A health check that cannot fail is worse than none, because it creates confidence. The fix is a check that exercises the thing the dependants need.

**The check that never passed.** The opposite case: the API image is built on a slim base without `curl`, and the check says `["CMD", "curl", "-f", "http://localhost:3000/readyz"]`. The service is healthy in every way except that the check cannot run, so the stack never becomes healthy and `up --wait` times out. The fix is a check that uses a tool inside the image (a language one-liner) or adding a tiny health binary at build time.

**The migration that ran twelve times.** A team runs schema migrations inside the API container at start-up. When the API is scaled to three replicas, three processes race to alter the schema. Moving the migration to a one-shot job that runs before the API (and is idempotent) gives one run, one place to read its output, and a failure that stops the release instead of creating a half-migrated database.

**The `down -v` reflex.** A developer who "always resets with down -v" runs it in the shared staging stack and deletes the volumes of a database that three testers were using. The team makes the staging stack's reset a separate, named script with a confirmation, and keeps plain `down` as the documented teardown.

## 7. Technical demonstration

Commands are for **Linux with Docker Engine and Compose v2**. Outputs are **illustrative** (shape, not captured text) because the authoring machine had no Docker; names, addresses, times and identifiers will differ. The Compose files and the file checker were run on the authoring machine (parsing and static checks only).

### 7.1 A small stack first: database, API, web

Save this as `compose.yaml` in an empty folder (with a `sim/` folder from the lab files, which holds the Dockerfile for the stand-in API). It shows the three ideas of the lesson in 40 lines: a health check, a condition, and a named volume.

```yaml
name: brewbase-mini

services:
  postgres:
    image: postgres:17
    environment:
      POSTGRES_USER: brewbase
      POSTGRES_PASSWORD: lab-only-password     # throwaway value, lab only
      POSTGRES_DB: brewbase
    volumes:
      - pgdata:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U brewbase -d brewbase"]
      interval: 5s
      timeout: 3s
      retries: 10
      start_period: 10s

  migrate:
    build: ./sim
    image: brewbase-sim:lab
    environment: { ROLE: migrate, DB_HOST: postgres, DB_PASSWORD: lab-only-password }
    restart: "no"
    depends_on:
      postgres:
        condition: service_healthy

volumes:
  pgdata:
```

Validate and run it:

```bash
docker compose config -q && echo "file is valid"
docker compose up -d --build
docker compose ps -a
docker compose logs migrate
```

```text
file is valid
NAME                     SERVICE    STATUS                     PORTS
brewbase-mini-migrate-1  migrate    Exited (0) 6 seconds ago
brewbase-mini-postgres-1 postgres   Up 20 seconds (healthy)    5432/tcp
{"ts": "...", "role": "migrate", "msg": "migration finished"}
```

Order of events: `postgres` started and, after a few health checks, became `healthy`; only then was `migrate` created; it ran, wrote its log line and exited with code 0. The `5432/tcp` column shows the container's port, not a published one: nothing is reachable from the host. Look at the health history:

```bash
docker inspect --format '{{json .State.Health}}' brewbase-mini-postgres-1 | python3 -m json.tool | head -20
```

```text
{
    "Status": "healthy",
    "FailingStreak": 0,
    "Log": [ { "Start": "...", "End": "...", "ExitCode": 0, "Output": "/var/run/postgresql:5432 - accepting connections\n" }, ... ]
}
```

Tear down both ways and notice what survives:

```bash
docker compose down           # containers and network removed
docker volume ls | grep brewbase-mini
docker compose down -v        # now the volume too
docker volume ls | grep brewbase-mini
```

```text
local     brewbase-mini_pgdata
```

After the first `down` the volume is still listed; after `down -v` the second `grep` prints nothing.

### 7.2 The full stack from the lab

The reference `compose.yaml` of LAB13 defines the seven services plus the job. Its important parts, abbreviated (the lab README lists the requirements, and `files/solution_compose.yaml` has the whole file):

```yaml
name: brewbase

x-sim: &sim                    # extension fields hold YAML anchors, reused below
  build: ./sim
  image: brewbase-sim:lab

services:
  web:
    image: nginx:1.27-alpine
    ports: ["8080:80"]
    volumes:
      - ./web/nginx.conf:/etc/nginx/conf.d/default.conf:ro
    networks: [edge]
    depends_on:
      orders-api: { condition: service_healthy }
    healthcheck:
      test: ["CMD", "wget", "-qO-", "http://127.0.0.1/healthz"]

  orders-api:
    <<: *sim
    environment: { ROLE: orders-api, DB_HOST: postgres, CACHE_HOST: cache, QUEUE_HOST: queue }   # abbreviated
    networks: [edge, backend]
    depends_on:
      migrate: { condition: service_completed_successfully }
      cache:   { condition: service_healthy }
      queue:   { condition: service_healthy }
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:3000/readyz', timeout=2)"]

  worker:
    <<: *sim
    restart: unless-stopped
    depends_on:
      inventory-api: { condition: service_healthy }
      queue:         { condition: service_healthy }
      migrate:       { condition: service_completed_successfully }
    healthcheck:      # the worker writes /tmp/heartbeat on every loop; the check reads its age
      test: ["CMD", "python", "-c", "import os, sys, time; sys.exit(0 if time.time() - os.path.getmtime('/tmp/heartbeat') < 30 else 1)"]
```

Three details worth reading closely:

- `web` has no `condition` problem: it waits for `orders-api` to be **healthy**, and `orders-api`'s health check calls `/readyz`, which in turn checks the database and the cache. A chain of meaningful checks gives a trustworthy start-up order.
- The `healthcheck.test` entries use the **exec form** (a list), so no shell is needed in the image. `wget` exists in the `nginx:alpine` image (BusyBox); the Python services use `python -c` because the slim image has no `curl`.
- The `x-sim` anchor with `<<: *sim` merges the `build` and `image` keys into each service that uses the stand-in image; the four roles build once and share the image tag `brewbase-sim:lab`.

Start it and look at the result:

```bash
docker compose up -d --build
docker compose ps
```

```text
NAME                      SERVICE        STATUS                    PORTS
brewbase-cache-1          cache          Up 50 seconds (healthy)   6379/tcp
brewbase-inventory-api-1  inventory-api  Up 40 seconds (healthy)
brewbase-orders-api-1     orders-api     Up 35 seconds (healthy)
brewbase-postgres-1       postgres       Up 55 seconds (healthy)   5432/tcp
brewbase-queue-1          queue          Up 55 seconds (healthy)   4369/tcp, 5671-5672/tcp, 15671-15672/tcp, 25672/tcp
brewbase-web-1            web            Up 30 seconds (healthy)   0.0.0.0:8080->80/tcp, [::]:8080->80/tcp
brewbase-worker-1         worker         Up 30 seconds (healthy)
```

(The durations are examples. `migrate` is not listed because it has exited; `docker compose ps -a` shows it with `Exited (0)`.) Only `web` shows a host mapping.

Place an order and watch it move:

```bash
curl -s -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
sleep 2
curl -s localhost:8080/api/orders/1
docker compose logs --tail 3 worker
```

```text
{"id": 1, "status": "PENDING"}
{"id": 1, "item": "latte", "qty": 1, "status": "CONFIRMED"}
{"ts": "...", "role": "worker", "msg": "order processed", "order_id": 1, "status": "CONFIRMED"}
```

The status changed from `PENDING` (written by the API) to `CONFIRMED` (written by the worker after the inventory reservation). Operate the stack:

```bash
docker compose logs -f --since 1m orders-api     # follow one service (Ctrl+C to stop)
docker compose exec postgres psql -U brewbase -d brewbase -c 'select id, item, status from orders'
docker compose restart worker
docker compose down && docker compose up -d      # the order survives: pgdata is a named volume
docker compose down -v                           # the order is gone with the volumes
```

### 7.3 Reading the effective configuration

```bash
docker compose config | head -40
docker compose config --services
docker compose config --volumes
```

`docker compose config` prints the file after merging and interpolation, with every shortcut expanded (`networks: [edge]` becomes a mapping, relative paths become absolute). It is the tool for "what will Compose actually do?". `--services` and `--volumes` print just the names, one per line, which makes them handy in scripts.

### 7.4 Migrating an old v1 file

An older repository contains this `docker-compose.yml` and a README that says `docker-compose up`:

```yaml
version: "3.8"
services:
  web:
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
    links:
      - api
    depends_on:
      - api
  api:
    build: ./sim
    container_name: brew_api
    environment:
      - DB_HOST=db
    depends_on:
      - db
  db:
    image: postgres:17
    volumes:
      - dbdata:/var/lib/postgresql/data
volumes:
  dbdata:
```

Problems, each a migration step:

1. `version: "3.8"` is obsolete: delete it, and add a `name:` so the project name does not depend on the folder.
2. `links:` is a legacy feature; services on the project network already resolve each other by name. Delete it.
3. `container_name: brew_api` fixes a container name; delete it so Compose can name and scope containers.
4. `depends_on` lists only wait for "started". Add health checks to `db` and `api` and use `condition: service_healthy`.
5. `db` has no password variable (the `postgres` image refuses to start without one); add it.
6. The command in the README becomes `docker compose up -d`; any script that called `brew_api` or `project_db_1` must use `docker compose exec api ...` instead.

The migrated file:

```yaml
name: brewbase
services:
  web:
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
    depends_on:
      api:
        condition: service_healthy
  api:
    build: ./sim
    environment:
      DB_HOST: db
    depends_on:
      db:
        condition: service_healthy
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:3000/readyz', timeout=2)"]
      interval: 5s
      timeout: 3s
      retries: 6
  db:
    image: postgres:17
    environment:
      POSTGRES_PASSWORD: lab-only-password
    volumes:
      - dbdata:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 5s
      timeout: 3s
      retries: 10
volumes:
  dbdata:
```

The offline checker in the lab (`python3 compose_lint.py <file>`) was run on both files during authoring. On the old file it reports `FAIL no obsolete top-level version key` and `FAIL api: no fixed container_name`; on the migrated file all 16 of its checks pass. Run `docker compose config -q` on your own machine as the authoritative test: the checker looks only at structure and does not replace the specification validation.

**Common errors.**

- `the attribute 'version' is obsolete, it will be ignored`: a warning, not an error. Delete the line.
- `no configuration file provided: not found`: you are not in the project folder, or the file name is not `compose.yaml` (use `-f`).
- `yaml: line 12: mapping values are not allowed in this context`: indentation or a missing space after a colon; `docker compose config` names the line.
- `service "api" depends on undefined service "db"`: typo in a service name.
- `service "web" depends on service "api" with condition service_healthy, but "api" has no healthcheck`: add a health check to `api` (or the image must define one).
- `dependency failed to start: container brewbase-postgres-1 is unhealthy`: the dependency's check failed `retries` times; read `docker compose logs postgres` and `docker inspect ... .State.Health` for the check's output.
- `Bind for 0.0.0.0:8080 failed: port is already allocated`: change the left side of the `ports` entry.
- `pull access denied` or `toomanyrequests`: Docker Hub rate limit or a wrong image name; `docker login` with a free account lifts the anonymous limit.

## 8. Hands-on lab

**C12-LAB13: Run the whole Brewbase system with Compose** (tier: local-containers, free, about 60 to 90 minutes). Full instructions: `labs/LAB13_Run_The_Whole_Brewbase_System_With_Compose/README.md`.

Summary: from a prepared folder containing the stand-in service sources and the nginx configuration, you write `compose.yaml` for the seven Brewbase components and the `migrate` job: two networks, two named volumes, one published port, a health check on every long-running service, and start-up order through `depends_on` conditions. You place an order through the web page or `curl` and watch it go from `PENDING` to `CONFIRMED`, then tear the stack down with and without removing volumes. `check.sh` runs an offline lint, `docker compose config -q`, checks that all long-running services are healthy and that `migrate` exited with code 0, and verifies that a new order reaches `CONFIRMED` within 10 seconds.

Quick start (Linux with Docker and Compose v2):

```bash
cd labs/LAB13_Run_The_Whole_Brewbase_System_With_Compose
bash setup.sh                 # creates ~/c12-lab13 with sim/, web/, a compose.yaml skeleton and the linter
cd ~/c12-lab13                # write compose.yaml, then:
python3 compose_lint.py compose.yaml --expect-services web,orders-api,inventory-api,worker,postgres,cache,queue
docker compose up -d --build
# then, from the lab folder (LAB_DIR=~/c12-lab13 is the default):
bash /path/to/labs/LAB13_Run_The_Whole_Brewbase_System_With_Compose/check.sh
```

`bash solution.sh` installs the reference `compose.yaml` and starts it (use it after your own attempt); `bash cleanup.sh` removes the stack, its volumes and the folder.

**Honest status.** The offline pieces were run on the authoring machine: the stand-in service logic against fake dependencies, the file linter on the reference solution, and `bash -n` on every script. The Compose and Docker commands themselves have **not** been executed, and the lab depends on public images (`nginx`, `python`, `postgres`, `valkey/valkey`, `rabbitmq`) and a `pip install` at build time. Expect to adjust small details on a first real run and report them.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Warning `the attribute 'version' is obsolete` | Old-style file | Delete the `version:` line |
| `docker-compose: command not found`, or tutorials using it | Compose v1 is retired and not installed | Use `docker compose` (plugin); install `docker-compose-plugin` |
| A service never appears after `up -d` | It waits for a dependency that never became healthy | `docker compose ps -a`; `docker compose logs <dependency>`; read the dependency's health log |
| A service is `unhealthy` although it works | The health check is wrong: wrong port or path, a tool missing in the image, a `localhost` that is IPv6-first, or a timeout shorter than the real response time | `docker inspect --format '{{json .State.Health}}'`; run the `test` command with `docker compose exec` yourself |
| Everything `healthy` yet requests fail | The check is too weak (`CMD true`, `/healthz` for a service whose dependency is down) | Test the real dependency in the check, or use a readiness endpoint |
| `migrate` runs on every `up`, and fails the second time | The migration is not idempotent | Use `IF NOT EXISTS` and versioned migrations |
| Changed `environment` and the container still has the old value | `restart` does not re-read the file | `docker compose up -d` (recreates changed services) |
| Changed the code and the container runs the old image | The image was not rebuilt | `docker compose up -d --build`, or use Compose Watch (next lesson) |
| Password in the file changed, database still wants the old one | PostgreSQL stores credentials in its data directory on first start | `docker compose down -v` for a throwaway stack, or `ALTER USER` for a real one |
| Two copies of the stack fight over ports and names | Same project name, fixed `container_name`, or the same host port | Different `-p` project names; remove `container_name`; change published ports |
| `network ... not found` or orphan warnings | The file changed and old objects remain | `docker compose down --remove-orphans` |
| Compose says the service name is invalid or YAML errors | Indentation, tabs, or unquoted special characters | `docker compose config` shows the line; use spaces only |
| Pull fails with `toomanyrequests` | Docker Hub anonymous pull limit (still active) | `docker login` with a free account, or use a pull-through cache or another registry |

**Debugging order for a stack that will not start:** `docker compose config -q` (file valid?) -> `docker compose ps -a` (which services exist, which exited?) -> `docker compose logs <service>` (why?) -> health log of any `unhealthy` dependency -> ports and names on the host.

## 10. Best practices

- Name the file `compose.yaml`, never write `version:`, and run `docker compose`, not `docker-compose`.
- Set `name:` at the top so the project does not depend on the directory name; avoid `container_name`.
- Pin image tags (`postgres:17`, `nginx:1.27-alpine`); avoid `latest`. For the cache use an explicit Valkey or Redis tag; Valkey (a BSD-licensed fork) and Redis are largely wire-compatible, but check which one your platform ships and mind the licence differences.
- Give every long-running service a health check that tests what its dependants need, using only tools present in the image.
- Order start-up with `depends_on` conditions; keep one-shot jobs (migrations) as separate services with `restart: "no"` and idempotent commands.
- Publish the minimum: only the entry point, ideally bound to `127.0.0.1` outside a shared dev box. Use separate networks for tiers.
- Keep passwords, tokens and keys out of the file; use `.env` files that are not committed for lab values, and Compose secrets (next lesson) for anything real.
- Treat `down -v` as destructive. Document the safe teardown (`down`) and keep the destructive one in a clearly named script.
- Validate in CI and before running: `docker compose config -q` is cheap and catches most structure errors.
- Remember what Compose is for: a single host and a reproducible stack for development, testing and small deployments. For scaling across machines and self-healing, see the limits of Compose in the next lesson (orchestration is C15).

## 11. Knowledge check

Answers are in `exercises/L13_answers.md`.

1. **(Multiple choice)** Which of these file starts are current for a new project?
   a) `version: "3.9"` at the top of `docker-compose.yml`  b) `name: brewbase` at the top of `compose.yaml`  c) `services:` after `version: 2`  d) `compose: v2`

2. **(Multiple choice)** `orders-api` has `depends_on: { migrate: { condition: service_completed_successfully } }`. The `migrate` container exits with code 1. What happens?
   a) `orders-api` starts anyway  b) `orders-api` is created but stopped immediately  c) `orders-api` is not started, and `up` reports that the dependency failed  d) Compose retries `migrate` forever

3. **(Conceptual)** Explain the difference between a container that is `running` and one that is `healthy`, and why `depends_on: condition: service_started` is not enough for a database.

4. **(Scenario)** The API image is `python:3.12-slim` and the health check is `["CMD", "curl", "-f", "http://localhost:3000/readyz"]`. The stack never becomes healthy although the API logs show it is serving. Diagnose and give two ways to fix it.

5. **(Calculation)** A health check has `interval: 5s`, `timeout: 3s`, `retries: 6` and `start_period: 10s`. The service needs 60 seconds to become ready and the check fails until then. Does the container become `unhealthy` before it is ready? Show your reasoning, and state what changes if `start_period` is `65s`. (Assume checks fail only for time spent waiting and each failing check takes its full interval.)

6. **(Scenario)** `docker compose up -d` succeeded yesterday. Today the `worker` service is missing from `docker compose ps`, and there is no error. List the first three commands you run and what each would reveal.

7. **(Practical)** Write the `depends_on` block for `worker` so that it starts only after PostgreSQL is healthy, the migration job has finished successfully, and the queue is healthy.

8. **(Predict the output)** In a folder named `shop`, a file has no `name:` key and defines service `api`, network `back` and volume `data`. What are the default container, network and volume names? What changes if you run `docker compose -p demo up -d`?

9. **(Conceptual)** List three differences a team must handle when moving from `docker-compose` v1 files and scripts to Compose v2.

10. **(Practical)** What is the difference between `docker compose down` and `docker compose down -v`, and which would you put in a CI cleanup step for a throwaway test stack? Which one is the default teardown for a developer's database?

## 12. Practical assignment

**Scenario.** A new Brewbase developer should be able to start the whole system with one command. Deliver the Compose file.

**Requirements.** Complete **C12-LAB13** and in addition:

1. `compose.yaml` has no `version:` key, sets `name: brewbase`, defines the seven services plus `migrate`, uses no `container_name`, and passes `python3 compose_lint.py compose.yaml` and `docker compose config -q`.
2. Every long-running service has a health check whose test exercises something real (a readiness endpoint, `pg_isready`, `valkey-cli ping`, `rabbitmq-diagnostics`, or the heartbeat file for the worker). Write one sentence per service in `HEALTH.md` explaining why that test is trustworthy.
3. Start-up order uses only `depends_on` conditions; there is no `sleep`.
4. Only `web` publishes a port.
5. An order placed via `POST /api/orders` reaches `CONFIRMED` within 10 seconds; `docker compose ps` shows all long-running services healthy.
6. Demonstrate persistence: place an order, run `docker compose down`, run `docker compose up -d`, and show that the order still exists; then show that `down -v` removes it.
7. Migrate the v1 file from section 7.4 of this lesson into a new file `migrated.yaml` (your own version) and list the changes you made in `HEALTH.md`.
8. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass, `HEALTH.md` justifies each health check, and the persistence demonstration (commands and output) is included. Hints: `exercises/L13_hints.md`. Reference solution: `exercises/L13_solution.md`.

## 13. Lesson summary

- Compose describes a multi-container application in one `compose.yaml`: services, networks, volumes (and later configs and secrets). It targets one host.
- No `version:` key; the tool is `docker compose` (v2 plugin). `docker-compose` v1 is retired; v2 names containers `project-service-1` and the project name scopes all objects.
- Services reach each other by service name on the project network; use extra networks to separate tiers; publish only what the host needs.
- A health check is a command with `interval`, `timeout`, `retries` and `start_period`; the tool it uses must exist in the image, and it should test what dependants need.
- `depends_on` conditions (`service_started`, `service_healthy`, `service_completed_successfully`) order start-up without sleeps; they do not manage restarts later.
- Run one-off jobs such as migrations as separate, idempotent services with `restart: "no"`.
- `up -d --build --wait`, `ps`, `logs`, `exec`, `restart`, `down`, `down -v`, `config`: know which ones delete data (`down -v`) and which re-read the file (`up -d`).

**Next:** C12-L14 layers development, CI and secret handling on top of this base file with override files, profiles and Compose Watch.

## 14. Further learning

All optional.

- **Docker Compose documentation** (Docker Inc.): the Compose Specification reference for every key used here, and the migration notes from v1. https://docs.docker.com/compose/
- **Awesome Compose (Docker samples)** (Docker Inc.): official sample stacks to read and adapt, from one service to databases and reverse proxies. https://github.com/docker/awesome-compose
- **DevOps Directive Docker Course** (Sid Palas): a free project-based course with a three-tier application containerised and composed. https://github.com/sidpalas/devops-directive-docker-course
