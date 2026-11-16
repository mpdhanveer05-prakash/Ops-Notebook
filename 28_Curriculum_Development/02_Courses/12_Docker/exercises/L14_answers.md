# C12-L14 Compose for development, CI and multiple environments: knowledge check answers

1. **b.** With no `-f` option Compose reads `compose.yaml` and, if present, `compose.override.yaml`, applying the override after the base. (a) ignores the automatic override; (c) and (d) reverse or drop the base.

2. **c.** `ports` is a list that is **appended** when files are merged, so both `8080:80` and `8081:80` are published. To avoid an unwanted base port, keep ports out of the base file (or use `!reset` on a recent Compose release).

3. Naming any file with `-f` makes Compose read **only** the named files, so the automatic `compose.override.yaml` is not applied. A CI job should be written that way so that developer conveniences (published ports, watch rules, debug variables) cannot leak into the test environment by accident, and so the job's configuration is exactly the files listed in the pipeline.

4. `${TAG:-dev}` with `TAG` unset gives `app:dev`. With `TAG` set to an empty string the `:-` form still uses the default (`:-` means "unset **or empty**"), so `app:dev` again. With `${TAG-dev}` an empty (but set) `TAG` yields an empty value, giving `app:` (a broken image name), while an unset `TAG` gives `app:dev`; the `-` form substitutes only when the variable is unset.

5. (a) **sync+restart**: the file must reach the container and a new process must load it. (b) **sync**: the template is read on every request, so copying is enough. (c) **rebuild**: a dependency file changes what the image build installs, which only a new image provides. (d) **sync+restart**: the file is read once at start-up, so the process must restart to read it. Credit the reasoning by what the change affects (live-read file, process start, image content).

6. Leaks: the value is visible in the Compose file (and in version control history once committed); in `docker compose config` output that people paste into tickets and chats; in `docker inspect` (`Config.Env`) and in the container's process environment (`/proc/<pid>/environ`); also in crash reports and "environment dump" screens. Replacement: put the value in a file outside version control (`./secrets/db_password.txt`), declare a top-level secret `db_password: { file: ./secrets/db_password.txt }`, list `db_password` under the `postgres` service, and set `POSTGRES_PASSWORD_FILE: /run/secrets/db_password`; the application services read the same path through their own `..._FILE` variable. Also add `secrets/` to `.gitignore`.

7. ```yaml
   services:
     tests:
       build: ./sim
       image: brewbase-sim:lab
       command: ["python", "/app/test_flow.py"]
       environment:
         BASE_URL: http://web
       networks: [edge]
       depends_on:
         web:
           condition: service_healthy
   ```
   Run: `docker compose -f compose.yaml -f compose.ci.yaml run --rm tests; echo $?` (or save the code with `RC=$?` and exit with it after cleanup). Clean up: `docker compose -f compose.yaml -f compose.ci.yaml down -v --remove-orphans`.

8. PostgreSQL reads the password variable only when it initialises an **empty** data directory; it stores the credentials in the data directory. On an existing volume, changing `POSTGRES_PASSWORD` or the `_FILE` variable has no effect, so the old password remains. For a test stack: `docker compose down -v` and start again so the new secret is used at initialisation. For a real database: change the password with SQL (`ALTER USER brewbase PASSWORD '...'`, taking the new value from the secret file) and then update the clients.

9. The service `psql` (or similar) belongs to a profile: with `--profile tools` there are seven services, without it six, so the seventh is optional and does not start by default. Running `docker compose run --rm psql` with no flag works anyway, because naming a service on the command line activates that service's profile.

10. Any four of: Compose manages one host only (no scheduling across machines, no recovery if the machine fails); no health-based self-healing (an unhealthy container stays up; restart policies react to process exit); updates are plain recreate operations with no rolling update, traffic shifting or automatic rollback; no autoscaling (`--scale` multiplies containers on the same host and cannot share one published host port); secrets and configuration are local files without an audited store or rotation; only part of the `deploy:` section is meaningful to Compose. An orchestrator such as Kubernetes (C15) covers scheduling, self-healing, rolling updates and autoscaling, with a secrets manager or the platform's secret handling covering the rest.
