---
id: C12-L14
course: C12
module: C12-M5
title: Compose for development, CI and multiple environments
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C12-L13]
environment: local-containers
cost: "Free. Docker Engine with the Compose v2 plugin and public images; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin (a release that includes `docker compose watch`)", "curl", "Python 3"]
diagrams: []
labs: [C12-LAB14]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Compose for development, CI and multiple environments

## 1. Lesson introduction

The Brewbase Compose file from the last lesson starts the system. Now three different people want to use it in three different ways, and each asks for a small, different change.

A developer wants the `orders-api` to pick up a code edit in a second, with the database reachable on a local port and a database shell one command away. A CI job wants the same services but no published ports (the build agent runs many jobs at once) and a test suite that runs against the **real** PostgreSQL and RabbitMQ, ending with an exit code the pipeline can act on. And a security reviewer has noticed that the database password sits in the Compose file in plain text, next to a pull request that is about to be merged.

The wrong answers are familiar: copy the file three times and let the copies drift, edit one file with `sed` before each use, or put `if` logic in a shell script around `docker compose`. The right answer is to keep **one base file** and add small, named layers on top: override files, profiles, variables and secrets. This lesson teaches those layers, the exact merge rules that decide what a layered configuration means, and how to review the result before running it.

**The problem this lesson solves:** adapting one Compose stack to development, testing and different environments without duplicated files, leaked secrets or surprises about what will actually run.

## 2. Prerequisites

- [C12-L13](L13_Compose_V2_Fundamentals_The_Brewbase_Stack_In_One_File.md): the seven-service stack, health checks, `depends_on` conditions, project names and the daily commands.
- [C12-L12](L12_Volumes_Bind_Mounts_And_Tmpfs_Keeping_Data_And_Configuration.md): bind mounts and ownership (Compose Watch is an alternative to bind-mounting source code).
- Basic YAML (mappings, lists, anchors). Pipeline design is not needed: C11-L04 covers CI/CD, and here you only see what Compose contributes to it.

**Self-check:**

1. Which command shows what Compose will actually run, after merging and variable substitution? (`docker compose config`.)
2. Does `docker compose down` delete named volumes? (No; only `down -v` does.)
3. Why is a password in `environment:` a weak place for a secret? (It is visible in the file, in `docker compose config`, in `docker inspect` and to anyone who can read the container's environment.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Layer configuration with `compose.override.yaml`, multiple `-f` files, `include` and profiles for dev, test and tooling.
2. Set up a live-reload development loop with Compose Watch (sync, rebuild, sync+restart).
3. Pass secrets and configs to services through Compose secrets rather than plain environment variables.
4. Render and review the effective configuration with `docker compose config` before running it.

## 4. Conceptual explanation

### 4.1 One base file, several layers

A **base file** (`compose.yaml`) holds everything that is true in every environment: which services exist, which images, which health checks, which networks and volumes. Anything that differs per environment lives in a separate layer:

| Layer | Holds | Typical content |
|---|---|---|
| `compose.yaml` | what is always true | services, images, networks, volumes, health checks, `depends_on` |
| `compose.override.yaml` | developer conveniences | published ports, bind mounts or watch rules, debug environment variables |
| `compose.ci.yaml` | test-run additions | the `tests` service, no published ports |
| `compose.prod.yaml` (illustrative) | environment-specific settings | restart policies, resource limits, real secret sources |
| `.env` | values for `${VARIABLES}` | image tags, host ports, lab passwords (not committed if real) |

The guiding rule: the base file must be valid and meaningful on its own, and each layer should be small enough to read in one screen.

### 4.2 Merging: how layers combine

Compose merges files **in order**: later files override earlier ones. There are two ways to select the files.

- **Automatic:** if you run `docker compose up` with no `-f` option, Compose reads `compose.yaml` **and**, if it exists, `compose.override.yaml` in the same folder. This is why the developer layer needs no extra typing.
- **Explicit:** `docker compose -f compose.yaml -f compose.ci.yaml up` reads exactly the files you name, in that order. **Naming any file with `-f` turns the automatic override off.** That is a feature: a CI job names its files and cannot pick up a developer's override by accident.

The merge rules, in the order you will meet them:

| Kind of value | Rule | Example |
|---|---|---|
| Scalar (`image`, `restart`, `user`) | The later file replaces the earlier one | `restart: "no"` overridden by `restart: unless-stopped` |
| Mapping (`environment` as a mapping, `labels`, `networks` as a mapping, `build`) | Merged key by key; for a repeated key the later value wins | adding one variable keeps the others |
| `ports`, `expose`, `dns`, `tmpfs` and similar lists | **Appended**: both lists apply | a base file with `"8080:80"` plus an override with `"8443:443"` publishes both |
| `volumes` | Merged by the **container path** (the mount target): the later entry for the same target replaces the earlier one | an override can replace a named volume with a bind mount at the same path |
| `command`, `entrypoint`, `healthcheck.test` | **Replaced** as a whole, never merged element by element | an override `command` completely replaces the base command |
| `depends_on` | Merged by service name | an override can add a dependency or change a condition |

Two consequences matter. Because `ports` are **appended**, you cannot remove a published port with an override that merely omits it. The clean design is the one in the lab: the base file publishes **nothing**, and the developer override adds `8080:80`. Second, a list written in the "short" syntax and in the "long" syntax for the same item may not merge the way you expect; `docker compose config` shows the result.

Recent Compose versions add the YAML tags `!reset` (clear a value inherited from an earlier file, e.g. `ports: !reset []`) and `!override` (replace instead of merge). They are useful but need a recent Compose release, so check `docker compose version` and prefer designs that do not need them.

### 4.3 `include`: composing large stacks

Merging layers **modifies the same services**. `include` does something different: it pulls in **another Compose file as a unit**, with its own relative paths and its own project context, so that a large system can be split by team or tier.

```yaml
include:
  - path: ./data/compose.yaml        # postgres, cache, queue as their own file

services:
  orders-api:
    depends_on:
      postgres:
        condition: service_healthy   # can depend on services from the included file
```

Each included file resolves its relative paths (build contexts, bind mounts, `env_file`) against **its own** directory, which is the main reason to use `include` instead of merging by hand. Including a file that defines the same service or resource name as the including file is an error; merging is for changing a service, `include` is for adding a self-contained group. (`include` needs a Compose release that supports it; check your version.)

### 4.4 Profiles: optional services

A service with `profiles: [tools]` is **not started** by a plain `docker compose up`. It starts only when the profile is enabled:

```bash
docker compose --profile tools up -d        # enable one profile
COMPOSE_PROFILES=tools,debug docker compose up -d   # or through the environment
docker compose --profile tools run --rm psql        # naming a profiled service also works
```

Services without a `profiles:` key always start. Profiles suit things that are sometimes useful and never part of the application proper: a `psql` shell container, an admin UI, a load generator, a mail catcher. Two rules: a service that has no profile cannot depend on a service that is in a profile that is not enabled (Compose reports an error), and `docker compose run <service>` automatically activates the profile of the service you name, so a developer can call a tool without remembering the flag.

### 4.5 Variables, `.env` files and defaults

Compose substitutes `${VARIABLE}` in the file **before** it validates or runs anything. Values come from, in decreasing priority: the shell environment of the `docker compose` command, the `.env` file in the project directory (or the file given with `--env-file`). The syntax:

| Form | Meaning |
|---|---|
| `${VAR}` | the value; empty string (with a warning) if unset |
| `${VAR:-default}` | `default` if `VAR` is unset **or empty** |
| `${VAR-default}` | `default` only if `VAR` is unset |
| `${VAR:?message}` | stop with `message` if `VAR` is unset or empty |
| `${VAR?message}` | stop with `message` only if unset |
| `$$` | a literal dollar sign |

Typical uses: `image: brewbase/orders-api:${TAG:-dev}` (a default for local runs) and `POSTGRES_PASSWORD: ${DB_PASSWORD:?set DB_PASSWORD in .env}` (fail early rather than start with an empty password). Do not confuse the project-level `.env` (which feeds substitution in the **file**) with a service's `env_file:` (which injects variables into the **container**). Never commit a `.env` that holds real credentials: add it to `.gitignore` and commit a `.env.example`.

### 4.6 Compose Watch: a live-reload development loop

Bind-mounting source code works, but it brings the ownership issues of lesson C12-L12, platform differences in file watching, and a container that no longer matches its image. **Compose Watch** takes a different approach: it watches files on the host and, according to rules you write, updates the running containers when something changes. The rules live under `develop.watch` in a service that has a `build:` section:

```yaml
services:
  orders-api:
    build: ./sim
    develop:
      watch:
        - action: sync               # copy the changed file into the container
          path: ./sim/VERSION
          target: /app/VERSION
        - action: sync+restart       # copy it, then restart the container
          path: ./sim/brewbase_sim.py
          target: /app/brewbase_sim.py
        - action: rebuild            # rebuild the image and recreate the container
          path: ./sim/Dockerfile
```

| Action | What happens | Use for |
|---|---|---|
| `sync` | The changed file is copied into the running container; nothing restarts | Interpreted code with its own reloader; static assets; templates and data files |
| `sync+restart` | Copy, then restart the container's main process | Configuration and code in languages without hot reload (our Python stand-in) |
| `rebuild` | Rebuild the image and recreate the container | Dependency manifests, the Dockerfile itself: anything baked into an image layer |
| `sync+exec` (newer releases) | Copy, then run a command in the container | A reload or compile command |

`path` is relative to the project folder; `target` is the path inside the container. `ignore:` lists patterns to skip (for example `node_modules`). Start it with `docker compose watch` (it also starts the stack if it is not running; `--no-up` assumes it already runs) or `docker compose up --watch`. The command stays in the foreground, printing what it synced; stop it with Ctrl+C.

Choose the action by what the change affects: **data and live-reloaded code: sync; code that needs a new process: sync+restart; anything in the image's build: rebuild.** A watch rule on a dependency file such as `package.json` with `sync` would copy the file and change nothing.

### 4.7 Secrets and configs

An environment variable is a bad home for a password: it appears in the Compose file, in `docker compose config`, in `docker inspect`, in `/proc/<pid>/environ`, and in the "dump the environment" screens of many frameworks and crash reporters. **Compose secrets** deliver sensitive values as **files** instead.

```yaml
services:
  postgres:
    image: postgres:17
    environment:
      POSTGRES_PASSWORD_FILE: /run/secrets/db_password    # the image reads the password from this file
    secrets:
      - db_password

secrets:
  db_password:
    file: ./secrets/db_password.txt                        # source on the host, not committed
```

Compose mounts the file read-only at `/run/secrets/db_password` inside the container. The official `postgres` image (like many other official images) understands the `_FILE` convention: a variable named `X_FILE` makes the image read `X` from that file. For your own application, read the file when you need the value (the lab's stand-ins do this with `DB_PASSWORD_FILE`).

Be precise about what this achieves. It keeps the value **out of the Compose file, out of `config` output and out of the environment**, and it limits which services see it (only those that list the secret). It does **not** encrypt anything: with a `file:` source the secret is a bind mount of a plain file, and anyone who can read the host file or exec into the container can read it. Real secret stores, rotation and access auditing belong to a secrets manager (C21 and the cloud courses). Compose secrets are the right habit and the right interface; they are not a vault.

**Configs** (`configs:` at top level, `configs:` in a service) work the same way for **non-sensitive** files such as `nginx.conf`: the file is mounted at a path you choose (default `/<name>` in the container) and is read-only. They give a cleaner declaration than a bind mount, because the file is named in the top-level section and can later come from other sources.

### 4.8 Reviewing before running: `config` and `--dry-run`

`docker compose config` prints the effective configuration: files merged, variables substituted, shortcuts expanded, paths made absolute. Use it as a code-review aid and as a CI step:

```bash
docker compose config -q                          # validate only; exit code 0 or not
docker compose -f compose.yaml -f compose.ci.yaml config      # see the CI view
docker compose --profile tools config --services  # which services exist with this profile
docker compose config --no-interpolate            # show ${VARS} unsubstituted
docker compose config --format json | jq '.services | keys'
```

The `--dry-run` flag, available on commands such as `up`, `down` and `build`, prints what Compose **would** do without doing it. It is useful for seeing which services would be recreated after a change. Note that `config` shows the Compose-level view; what a container really received is in `docker inspect`.

One security reminder: `docker compose config` prints environment values in clear. Do not paste its output into a ticket if the file contains real secrets, which is another reason to keep them out of the file.

### 4.9 Compose in CI

A CI job treats Compose as a disposable test environment. The pattern:

```bash
docker compose -f compose.yaml -f compose.ci.yaml build
docker compose -f compose.yaml -f compose.ci.yaml run --rm tests ; RC=$?
docker compose -f compose.yaml -f compose.ci.yaml logs --no-color > compose-logs.txt   # keep evidence
docker compose -f compose.yaml -f compose.ci.yaml down -v --remove-orphans
exit $RC
```

Points that make it reliable:

- `docker compose run --rm tests` starts the dependencies of `tests` (waiting for their health conditions), runs the command, and exits with the **command's exit code**. The pipeline sees pass or fail without parsing output. The alternative is `up --abort-on-container-exit --exit-code-from tests`.
- Always clean up, even when the tests fail, so the agent is not left with containers and volumes (`down -v --remove-orphans` in an "always" step).
- Use a unique project name per job (`-p ci-$JOB_ID` or `COMPOSE_PROJECT_NAME`) so concurrent jobs do not share networks and volumes, and publish **no** host ports (the base file already publishes none).
- Keep the logs as a build artifact when something fails: `docker compose logs` after the failure is gold; after `down` it is gone.
- Public images are subject to Docker Hub pull limits; authenticate pulls or use a registry cache on busy agents (lesson C12-L16).
- This course shows only what Compose contributes. Pipelines, caching, parallelism and promotion are C11.

### 4.10 Limits of Compose for production

Compose is excellent for development, tests and small single-host deployments. Know where it stops, so you recognise when to move on:

- **One host.** Compose manages the containers of one Docker engine. There is no scheduling across machines and no automatic recovery if the machine dies.
- **No self-healing based on health.** An `unhealthy` container stays up; `restart:` policies react to the process exiting, not to a failing check.
- **Simple updates.** `up -d` recreates a changed service; there are no rolling updates with traffic shifting or automatic rollback.
- **No autoscaling**, and `--scale` only multiplies containers on the same host (with a published port, replicas cannot share one host port).
- **Secrets and configuration are local files**, not an audited store with rotation.
- **Partial support for the `deploy:` section**: some keys (such as resource limits) are honoured by Compose, others exist for orchestrators.

Where those limits matter, orchestration takes over: Kubernetes (C15) for most teams, with Docker Swarm remaining a niche option. A reasonable path is to keep Compose for local development and CI, and let the same images run under the orchestrator. For a small internal tool on a single VM, Compose with a restart policy, backups and monitoring can be a perfectly sound production choice, if the team accepts the limits above.

## 5. Architecture and working principles

### 5.1 From files to a running project

```text
 compose.yaml ──┐
 compose.override.yaml (auto, only without -f) ─┤
 -f extra files ──┘                             ├─> merge in order ─> interpolate ${VARS} ─> validate ─> plan ─> containers
 shell environment, .env (--env-file) ──────────┘                      (docker compose config shows this result)
```

1. **Select files.** No `-f`: `compose.yaml` plus `compose.override.yaml`. With `-f`: exactly the named files, in order.
2. **Merge** them with the rules of section 4.2.
3. **Interpolate** `${VAR}` from the shell environment first, then `.env`.
4. **Validate** against the Compose Specification and enable the requested profiles.
5. **Plan and apply** as in lesson C12-L13.

Everything from step 1 to step 4 is visible without running anything: `docker compose config`. That is why reviewing the **rendered** result, not the layers, is the correct way to approve a change.

### 5.2 The three views of the Brewbase stack

The lab turns one base file into three working configurations.

| | Development (`docker compose up`) | CI (`-f compose.yaml -f compose.ci.yaml`) | Tools |
|---|---|---|---|
| Files read | `compose.yaml` + `compose.override.yaml` | `compose.yaml` + `compose.ci.yaml` | add `--profile tools` |
| Published ports | `8080:80` on `web` (from the override) | none | none |
| Source changes | Compose Watch rules on `orders-api` | not used | not used |
| Extra services | none | `tests` (runs the API test suite) | `psql` (database shell) |
| Database password | secret file `./secrets/db_password.txt` | the same secret file | the same secret file |
| Ends with | you stop it | exit code of `tests` | exit of the shell |

The base file stays free of ports, watch rules and test code. A reviewer reading it sees the architecture; a reviewer reading the override sees what is convenient but not essential.

### 5.3 Where the secret goes

Follow the database password through the system:

1. `setup.sh` generates a random value into `./secrets/db_password.txt` on the host and `.gitignore` lists `secrets/`, so it is never committed.
2. The top-level `secrets:` element names it `db_password` and says where the source file is.
3. Each service that lists `db_password` gets the file read-only at `/run/secrets/db_password`; services that do not list it have no access to it.
4. PostgreSQL reads `POSTGRES_PASSWORD_FILE` on **first start** to create the user with that password; the application services read `DB_PASSWORD_FILE` whenever they connect.
5. `docker compose config` shows `db_password` as a file source path, never as a password; `docker inspect` shows `POSTGRES_PASSWORD_FILE=/run/secrets/db_password`, a path, not a value.

Because PostgreSQL stores the password in its data directory when it first initialises, switching an **existing** database from a literal password to a secret requires either a new volume (a test stack: `down -v`) or an `ALTER USER` statement (a real database). The lab uses `down -v`.

### 5.4 The watch loop

With `docker compose watch` running:

1. Compose reads the `develop.watch` rules and starts watching the listed host paths.
2. You save `sim/VERSION`. Compose copies the file into the container at `/app/VERSION`. The container is **not** restarted; the application reads the file on every request to `/version`, so the next request returns the new value.
3. You save `sim/brewbase_sim.py`. Compose copies it and restarts the container's process, so the new code runs. The container keeps its identity (same container, new process), unlike `rebuild`.
4. You edit the Dockerfile (for example, add a package). Compose rebuilds the image and recreates the container; this is the slow path, used only when the image changes.

The speed difference between the three paths is the reason to classify files deliberately instead of using `rebuild` for everything. (Any timing you observe is specific to your machine; the lab asserts behaviour, not durations, except for a 30 second upper bound on the sync.)

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**One file, three copies.** A project has `docker-compose.yml`, `docker-compose.dev.yml` and `docker-compose.staging.yml`, each a full copy. A change to a health check lands in two of them; staging runs for a month with the old check and fails differently from dev. After moving to a base plus small overrides, a diff of the override shows exactly what differs between environments, and the health check exists once.

**The override that opened the database to the world.** A developer's override publishes `5432:5432` for convenience. The CI job runs `docker compose up` without `-f`, picks up the override automatically, and publishes the port on a shared build agent, where two jobs collide on the port and fail intermittently. The CI job now names its files with `-f`, and the base file publishes nothing.

**The secret in the screenshot.** A team debugging a deployment pastes the output of `docker compose config` into a chat. It contains the database password from an `environment:` entry. The password is rotated and the file changed to use a secret file. The lesson the team writes down: the effective configuration is as sensitive as the file it came from.

**Tests against a mock that never existed.** An API test suite passes against an in-memory fake of the database and a stub of the queue, and the first deployment fails because a real PostgreSQL rejects a query the fake accepted. A `compose.ci.yaml` that runs the same tests against real PostgreSQL and RabbitMQ containers, with health-gated start-up, catches the class of problems before merge. The cost is a minute or two more per run, which the team accepts for the signal.

**Compose in production, for a while.** A small internal tool runs under Compose on one VM, with `restart: unless-stopped`, nightly volume backups and an external uptime check. It works for two years. When a second tool needs high availability and zero-downtime releases, the team moves both to an orchestrator, reusing the same images and most of the configuration. The decision rested on the requirements (availability, deployment style), not on Compose being "not for production".

## 7. Technical demonstration

Commands are for **Linux with Docker Engine and a Compose v2 that supports `watch`**. Outputs are **illustrative** (shape, not captured text) because the authoring machine had no Docker; identifiers and times will differ. The Compose files below are the lab's reference files; their structure was parsed and checked offline.

### 7.1 Overrides and the merge

Base file excerpt (`compose.yaml`): no host port, a literal-free password reference, and a restart policy:

```yaml
services:
  web:
    image: nginx:1.27-alpine
    restart: "no"
    networks: [edge]
```

Override (`compose.override.yaml`):

```yaml
services:
  web:
    ports:
      - "8080:80"
    restart: unless-stopped
    environment:
      DEBUG: "1"
```

```bash
docker compose config | sed -n '/^  web:/,/^  [a-z]/p'
```

```text
  web:
    environment:
      DEBUG: "1"
    image: nginx:1.27-alpine
    networks:
      edge: null
    ports:
      - mode: ingress
        target: 80
        published: "8080"
        protocol: tcp
    restart: unless-stopped
```

Scalars (`restart`) were replaced; the `environment` mapping was added; `ports` came from the override. Now select only the base file and see the difference:

```bash
docker compose -f compose.yaml config | grep -c published
```

```text
0
```

Naming the file with `-f` switched the automatic override off, so there is no published port.

### 7.2 Variables with defaults and required values

```yaml
services:
  postgres:
    image: postgres:${PG_TAG:-17}
    environment:
      POSTGRES_PASSWORD: ${DB_PASSWORD:?set DB_PASSWORD}
```

```bash
docker compose config
echo "DB_PASSWORD=lab-only" > .env
docker compose config | grep -E 'image|PASSWORD'
```

```text
error while interpolating services.postgres.environment.POSTGRES_PASSWORD: required variable DB_PASSWORD is missing a value: set DB_PASSWORD
    image: postgres:17
      POSTGRES_PASSWORD: lab-only
```

The first run stops early with the message you wrote; after creating `.env` the same command succeeds, and `${PG_TAG:-17}` used its default because `PG_TAG` is unset. (The exact wording of the error varies between versions.)

### 7.3 Profiles

```yaml
services:
  psql:
    image: postgres:17
    profiles: [tools]
    entrypoint: ["psql", "-h", "postgres", "-U", "brewbase", "-d", "brewbase"]
```

```bash
docker compose config --services | grep -c psql
docker compose --profile tools config --services | grep -c psql
docker compose run --rm psql -c 'select 1'
```

```text
0
1
```

(The third command activates the profile because it names the service; it opens `psql` against the running database and runs the query.)

### 7.4 Compose Watch, step by step

With the stack running (`docker compose up -d --build`) and the watch rules of section 4.6 in `compose.override.yaml`:

```bash
# terminal 1
docker compose watch --no-up
# terminal 2
curl -s localhost:8080/api/version
echo "dev-1" > sim/VERSION
sleep 2
curl -s localhost:8080/api/version
docker compose ps -q orders-api        # note the container id; run it again after each edit
```

```text
{"version": "0.1.0"}
{"version": "dev-1"}
```

Terminal 1 prints a line for each synced file, for example `Syncing "orders-api" after 1 changes`. The container id printed by `ps -q` is the same before and after the `VERSION` edit: the file was synced into the running container. Now edit `sim/brewbase_sim.py` (add a comment) and save it: the log shows a sync **and a restart** of the service, and `ps -q` still shows the same container id because a restart keeps the container. Finally append a comment line to `sim/Dockerfile`: the log shows a rebuild, and the container id **changes** because the container was recreated. Stop the watcher with Ctrl+C in terminal 1.

### 7.5 Secrets

```bash
mkdir -p secrets && openssl rand -hex 16 > secrets/db_password.txt
printf 'secrets/\n.env\n' >> .gitignore
docker compose down -v              # the old database held the old password
docker compose up -d --build
docker compose exec orders-api sh -c 'ls -l /run/secrets; echo "has value: $(test -s /run/secrets/db_password && echo yes)"'
docker compose config | grep -n -A2 'secrets:' | head
docker inspect brewbase-orders-api-1 --format '{{json .Config.Env}}' | tr ',' '\n' | grep -i password
```

```text
-r--r--r-- 1 root root 33 ... db_password
has value: yes
  secrets:
    db_password:
      file: /home/you/c12-lab14/secrets/db_password.txt
"DB_PASSWORD_FILE=/run/secrets/db_password"
```

The environment contains the **path** of the secret, not its value; the file is mounted read-only (mode `-r--r--r--`) and is readable by the container's non-root user. (The file size of 33 bytes is 32 hexadecimal characters plus a newline: `openssl rand -hex 16` prints 16 random bytes as 32 hex characters.)

### 7.6 The CI run and its exit code

```bash
docker compose down -v
docker compose -f compose.yaml -f compose.ci.yaml run --rm tests
echo "exit code: $?"
docker compose -f compose.yaml -f compose.ci.yaml down -v --remove-orphans
```

```text
test_order_is_created_pending_or_later (__main__.OrderFlow) ... ok
test_order_reaches_confirmed_within_10_seconds (__main__.OrderFlow) ... ok
test_web_is_up (__main__.OrderFlow) ... ok

----------------------------------------------------------------------
Ran 3 tests in 2.3s

OK
exit code: 0
```

(The test duration shown is an example.) To see failure propagate, point the tests at an address that does not exist: `docker compose -f compose.yaml -f compose.ci.yaml run --rm -e BASE_URL=http://nowhere tests`. The tests report errors and the exit code is non-zero (typically 1), which is what a pipeline step reacts to.

### 7.7 A dry run

```bash
docker compose up -d --dry-run
```

```text
 DRY-RUN MODE -  Container brewbase-postgres-1  Running
 DRY-RUN MODE -  Container brewbase-orders-api-1  Recreate
```

If a configuration change would recreate a service, the dry run says so without touching anything. (Wording differs between versions.)

**Common errors.**

- `error while interpolating ...: required variable X is missing a value`: the variable is not set in the shell or `.env`; this is the `:?` guard doing its job.
- `service "tests" depends on undefined service "web"`: you ran the CI file alone; it extends the base file, so pass both with `-f`.
- `unknown shorthand flag` or `unknown command: watch`: the Compose plugin is too old; upgrade it.
- `watch` reports `service "x" does not have a build section`: rebuild and sync actions need `build:`.
- The edit does not show up: the watch `path` does not match the changed file, or the target path inside the container is not the one the program reads.
- `secret "db_password": file ... not found`: the host file is missing; secrets are not created by Compose.
- `password authentication failed for user "brewbase"` after switching to a secret: the database volume still holds the old password; recreate the stack with `down -v` (test) or alter the user (real).
- An error that mentions a conflict with an imported resource: an `include`d file and the including file define the same service (or network, or volume) name. Rename one, or combine the files with `-f` merging instead of `include`.

## 8. Hands-on lab

**C12-LAB14: A dev loop and a CI test run from the same stack** (tier: local-containers, free, about 75 to 90 minutes). Full instructions: `labs/LAB14_A_Dev_Loop_And_A_CI_Test_Run_From_The_Same_Stack/README.md`.

Summary: you start from the LAB13 stack (literal password, published port in the base file) and refactor it into a base file with no published ports and a Compose secret for the database password, a `compose.override.yaml` with the web port and Compose Watch rules for `orders-api` (sync, sync+restart and rebuild), a `tools` profile with a `psql` shell, and a `compose.ci.yaml` with a `tests` service that runs the API test suite (included in the stand-in image) against the real PostgreSQL and RabbitMQ containers. You show that editing `sim/VERSION` changes the running service within 30 seconds without recreating the container, and that the CI flow ends with exit code 0. `check.sh` does all of that automatically, including starting and stopping the stack.

Quick start (Linux with Docker and a recent Compose v2):

```bash
cd labs/LAB14_A_Dev_Loop_And_A_CI_Test_Run_From_The_Same_Stack
bash setup.sh            # ~/c12-lab14: sources, the LAB13 compose.yaml, a generated secret file
cd ~/c12-lab14           # edit compose.yaml, write compose.override.yaml and compose.ci.yaml
bash /path/to/labs/LAB14_A_Dev_Loop_And_A_CI_Test_Run_From_The_Same_Stack/check.sh
```

`bash solution.sh` installs the three reference files and starts the dev stack (use it after your own attempt); `bash cleanup.sh` removes everything.

**Honest status.** Offline, on the authoring machine, the lab's Compose files were parsed and checked for structure, the stand-in services were exercised against fakes (including the `/version` route and the dropped-connection behaviour used later), and every script passed `bash -n`. The Docker and Compose commands, in particular `docker compose watch`, have **not** been run. The watch check in `check.sh` is time sensitive and may need a rerun.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| A published port appears in CI that you did not write | The automatic `compose.override.yaml` was merged | Name the files with `-f` in CI; keep ports out of the base file |
| Override `ports` entry cannot remove a base port | List values are appended, not replaced | Move the port to the override only; or use `!reset` on a recent Compose |
| Override `command` ignored or doubled | `command` is replaced as a whole | Write the full command in the override |
| `${VAR}` is empty with a warning | Variable not in the shell or `.env` | Provide it, or use `${VAR:-default}` / `${VAR:?message}` |
| `.env` changes seem ignored | The shell already exports the variable (shell wins), or the container did not restart | `docker compose config` to see the value; `up -d` to apply |
| `watch` does nothing | No `develop.watch`, wrong `path`, or the service has no `build` | Compare the path with the changed file; run `docker compose watch` and read its output |
| Code changed but the old behaviour persists | `sync` used for code that needs a restart | Use `sync+restart`; use `rebuild` for dependency or Dockerfile changes |
| Secret file not found | The host file does not exist or the path is wrong | Paths are relative to the project directory; generate the file first |
| `password authentication failed` after adding a secret | The existing volume holds the old password | `down -v` (test stacks), or `ALTER USER` |
| CI job leaves containers behind | Cleanup is skipped when tests fail | Put `down -v --remove-orphans` in an always-run step |
| Two CI jobs interfere | Same project name or published ports | Unique `-p` per job; no host ports |
| `up --wait` times out in CI | A health check that cannot pass, slow image pulls, or too short a timeout | Read health logs; pre-pull images; raise `--wait-timeout` |
| `config` output pasted publicly contains secrets | Values were in `environment:` | Rotate them; move to secrets |

**Debugging order:** `docker compose config` (is the merged result what I think?) -> `--dry-run` (what would change?) -> `ps -a` and `logs` (what happened?) -> health log -> the host (ports, files, permissions).

## 10. Best practices

- Keep the base file complete but environment-neutral: no host ports, no secrets, no developer shortcuts.
- Use `compose.override.yaml` for developer conveniences only; in CI and production always name files with `-f` so nothing is picked up implicitly.
- Review the **rendered** configuration (`docker compose config`) in pull requests that touch Compose files; run `config -q` in CI.
- Provide defaults for harmless variables (`${TAG:-dev}`) and use `:?` for values that must exist; commit `.env.example`, never a `.env` with real values.
- Pass sensitive values as secrets (files), not `environment:`; know that this is hygiene, not encryption, and use a real secrets manager for production credentials.
- Use profiles for optional tools so the default `up` stays small and fast.
- Choose Watch actions by what changed: sync for data and live-reload code, sync+restart for code without reload, rebuild for anything in the image build.
- In CI: unique project names, no published ports, `run --rm` for the exit code, logs saved before `down`, and `down -v --remove-orphans` in an always step.
- Be honest about the limits: choose Compose for development, tests and small single-host services; plan the move to an orchestrator when you need multi-host scheduling, rolling updates or self-healing.

## 11. Knowledge check

Answers are in `exercises/L14_answers.md`.

1. **(Multiple choice)** You run `docker compose up` in a folder containing `compose.yaml` and `compose.override.yaml`. Which files does Compose read?
   a) only `compose.yaml`  b) both, with the override applied after the base  c) only the override  d) both, but the base is applied after the override

2. **(Multiple choice)** The base file publishes `"8080:80"` for `web`. An override publishes `"8081:80"` for the same service. What ports are published when both are merged?
   a) only 8081  b) only 8080  c) both 8080 and 8081  d) neither, because the merge conflicts

3. **(Conceptual)** Explain what happens to the automatic `compose.override.yaml` when you run `docker compose -f compose.yaml -f compose.ci.yaml up`, and why a CI job should be written that way.

4. **(Predict the output)** Given `image: app:${TAG:-dev}` and a shell where `TAG` is unset, what image does Compose use? What if `TAG` is set to an empty string? What changes if the expression is `${TAG-dev}`?

5. **(Scenario)** For each change in a development session, choose the Compose Watch action (sync, sync+restart or rebuild) and justify it: (a) a Python file changed, the application has no auto-reload; (b) a static HTML template read on every request; (c) `requirements.txt` gained a new dependency; (d) a settings JSON file read once at start-up.

6. **(Scenario)** A teammate puts `POSTGRES_PASSWORD: s3cret` in `compose.yaml` and says "it is only the dev database". Give three concrete ways that value leaks, and describe the secret-based replacement for PostgreSQL, naming the file path in the container.

7. **(Practical)** Write the `compose.ci.yaml` service `tests` that builds from `./sim`, runs `python /app/test_flow.py`, uses `BASE_URL=http://web`, joins the `edge` network and starts only after `web` is healthy. Then write the command that runs it so that the pipeline receives the test exit code, and the one that cleans up.

8. **(Conceptual)** Why does switching an existing PostgreSQL database from `POSTGRES_PASSWORD` to `POSTGRES_PASSWORD_FILE` not change the password the server accepts, and how do you handle it for a test stack and for a real database?

9. **(Predict the output)** `docker compose --profile tools config --services` prints seven names and `docker compose config --services` prints six. What does this tell you about the Compose file, and what happens if you run `docker compose run --rm psql` without any flag?

10. **(Conceptual)** Name four limits of Compose that make it unsuitable as the only platform for a service that needs high availability and zero-downtime releases, and say what moves in to cover them.

## 12. Practical assignment

**Scenario.** The Brewbase team needs one Compose setup that supports local development, a CI test run and a database shell without copies of the file, and without a plain-text password.

**Requirements.** Complete **C12-LAB14** and in addition:

1. `compose.yaml` publishes no ports, contains no literal database password, and defines a top-level secret `db_password`.
2. `compose.override.yaml` publishes `8080:80` and defines Compose Watch rules with all three actions (sync, sync+restart, rebuild) for `orders-api`; `README.dev.md` explains in one sentence per rule why that action fits that file.
3. The `tools` profile provides `psql`; `docker compose config --services` omits it and `docker compose --profile tools config --services` lists it.
4. `compose.ci.yaml` provides the `tests` service; `docker compose -f compose.yaml -f compose.ci.yaml run --rm tests` returns exit code 0, and returns a non-zero code when `BASE_URL` points at a wrong address (include both outputs).
5. Show that editing `sim/VERSION` while `docker compose watch --no-up` runs changes `/api/version` within 30 seconds and that the container id before and after is the same.
6. `RENDERED.md` contains the output of `docker compose config` for the dev view and for the CI view (with no secret value in either), and two sentences explaining each difference between them.
7. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass, the evidence files exist, and a reviewer can reproduce the dev and CI views from the files alone. Hints: `exercises/L14_hints.md`. Reference solution: `exercises/L14_solution.md`.

## 13. Lesson summary

- Keep one base file and layer environment-specific changes: `compose.override.yaml` (automatic when no `-f`), explicit `-f` files for CI and other environments, `include` for composing self-contained groups, profiles for optional services.
- Merge rules: scalars replaced, mappings merged, `ports` and similar lists appended, volumes merged by target path, `command`/`entrypoint` replaced. Naming any file with `-f` disables the automatic override.
- Variables: `${VAR:-default}` and `${VAR:?error}`; shell environment beats `.env`; `.env` feeds substitution, `env_file:` feeds containers; do not commit real values.
- Compose Watch updates containers from host changes: `sync` (copy), `sync+restart` (copy and restart), `rebuild` (new image); pick the action by what the change affects.
- Compose secrets deliver values as files under `/run/secrets`, keep them out of the file, `config` output and the environment; they are not encryption.
- `docker compose config` (and `--dry-run`) is the review tool: look at the rendered result, not the layers.
- In CI use named files, unique project names, no published ports, `run --rm` for the exit code, saved logs and an always-run cleanup.
- Compose is single-host and has no health-based self-healing, rolling updates or autoscaling; orchestration (C15) takes over when those matter.

**Next:** C12-L15 uses everything from M5 to find and fix a broken stack, starting from the symptom users see.

## 14. Further learning

All optional.

- **Docker Compose documentation** (Docker Inc.): the reference for merge, `include`, profiles, secrets and `watch`, with the details for your version. https://docs.docker.com/compose/
- **Awesome Compose (Docker samples)** (Docker Inc.): sample stacks with development and production variants to read and compare. https://github.com/docker/awesome-compose
