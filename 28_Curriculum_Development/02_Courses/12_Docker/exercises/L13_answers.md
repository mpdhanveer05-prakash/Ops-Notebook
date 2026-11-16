# C12-L13 Compose v2 fundamentals: knowledge check answers

1. **b.** A current file is `compose.yaml`, optionally with a top-level `name:`. (a) and (c) use the obsolete `version` key (the tool ignores it and warns), and (d) is not a Compose key.

2. **c.** With `service_completed_successfully`, Compose waits for `migrate` to finish and requires exit code 0. A non-zero exit means the dependency failed, `orders-api` is not started, and `docker compose up` reports the failed dependency. (a) ignores the condition; (b) the container is never created; (d) Compose does not retry a one-shot job unless a restart policy says so.

3. A `running` container only tells you that the main process exists. A `healthy` container has passed its health check, which is a command run inside the container that tests whether the service can really do its job. A database process starts within a moment but accepts connections only after recovery and initialisation, which may take seconds. `service_started` releases the dependants as soon as the process exists, so they try to connect too early and fail or crash; `service_healthy` waits for a check such as `pg_isready` to succeed.

4. The image `python:3.12-slim` contains no `curl`, so the check command fails every time with "executable file not found", and the container never becomes healthy even though the service works. Evidence: `docker inspect --format '{{json .State.Health}}'` shows the failing output, and `docker compose exec api curl` fails. Fixes: (1) use a tool that exists, for example `["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:3000/readyz', timeout=2)"]`; (2) install `curl` in the image at build time (it works but enlarges the image and the attack surface); (3) build a tiny health command into the application. Credit also using `127.0.0.1` rather than `localhost` if the service listens only on IPv4.

5. Failures during `start_period` (10 s) are not counted. After it ends, each failing check counts, and with `retries: 6` and a check about every 5 s the sixth consecutive failure arrives roughly 6 x 5 = 30 s later, so at about 40 s after start. The service is not ready until 60 s, so the container is marked **`unhealthy` before it is ready** (it can return to `healthy` after the first successful check, but a dependant that waits with `service_healthy` may already have been told that the dependency failed). With `start_period: 65s` no failure is counted until 65 s; the first successful check at about 60 s ends the grace period and the status becomes `healthy`, so the container never reports `unhealthy`. (Allow answers within one interval of these figures: the exact moment depends on when the checks run.)

6. (1) `docker compose ps -a`: is `worker` listed with state `Created` (never started) or `Exited`? (2) `docker compose up -d` again (or `docker compose events`): the output names a dependency that failed or is unhealthy, for example `dependency failed to start: container ... is unhealthy`. (3) `docker compose logs <dependency>` and `docker inspect --format '{{json .State.Health}}' <dependency container>`: why the dependency's check fails (wrong port, missing tool, real service failure). A fourth useful command is `docker compose config` to confirm the `depends_on` conditions and environment as Compose sees them.

7. ```yaml
   depends_on:
     postgres:
       condition: service_healthy
     migrate:
       condition: service_completed_successfully
     queue:
       condition: service_healthy
   ```

8. With no `name:` the project name is the directory name `shop`. Container: `shop-api-1`; network: `shop_back`; volume: `shop_data` (plus `shop_default` if any service uses the default network). With `-p demo` the project name is `demo`, and the objects become `demo-api-1`, `demo_back` and `demo_data`: a second, independent copy of the stack with separate data.

9. Any three of: the command is `docker compose` (plugin) instead of `docker-compose`; the `version:` key is obsolete and is deleted; generated container names use hyphens (`project-service-1`) instead of underscores, so scripts that refer to names break (use `docker compose exec <service>`); `depends_on` conditions with health checks are available and replace wait scripts; `links` and `container_name` are no longer needed or recommended; the preferred file name is `compose.yaml`; builds go through BuildKit; some v1-only options are gone or changed, so run `docker compose config` on each old file and read the warnings.

10. `docker compose down` removes the containers and the networks but **keeps the named volumes**; `down -v` also removes the project's named volumes (and the data in them). In a CI cleanup step for a throwaway test stack use `down -v` (often with `--remove-orphans`) so nothing is left behind and the next run starts clean. For a developer's local database use plain `down`, so the data survives, and use `down -v` only when you deliberately want to reset.
