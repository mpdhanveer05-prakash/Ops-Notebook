# C12-L14 A dev loop and a CI test run from the same stack: reference solution and marking notes

`labs/LAB14_A_Dev_Loop_And_A_CI_Test_Run_From_The_Same_Stack/solution.sh` installs three reference files from the lab's `files/` folder: `solution_compose.yaml` (as `compose.yaml`), `solution_override.yaml` (as `compose.override.yaml`) and `solution_ci.yaml` (as `compose.ci.yaml`). The offline linter passes all of its checks on the base file; the Docker and Compose commands (including `docker compose watch`) were not run during authoring.

## The three files in brief

`compose.yaml` (base): the LAB13 services with these changes: the `web` service has **no** `ports`; `DB_PASSWORD` is replaced by `DB_PASSWORD_FILE: /run/secrets/db_password` in the shared environment; `POSTGRES_PASSWORD_FILE: /run/secrets/db_password` replaces the literal PostgreSQL password; `secrets: [db_password]` is added to `postgres`, `migrate`, `orders-api`, `worker` and `psql`; a `psql` service with `profiles: [tools]` and an `sh -c` entrypoint that reads the secret into `PGPASSWORD`; and a top-level `secrets:` block with `db_password: { file: ./secrets/db_password.txt }`.

`compose.override.yaml`:

```yaml
services:
  web:
    ports:
      - "8080:80"
  orders-api:
    develop:
      watch:
        - action: sync
          path: ./sim/VERSION
          target: /app/VERSION
        - action: sync+restart
          path: ./sim/brewbase_sim.py
          target: /app/brewbase_sim.py
        - action: rebuild
          path: ./sim/Dockerfile
```

`compose.ci.yaml`:

```yaml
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

## Why each rule uses its action (model `README.dev.md` lines)

- `sim/VERSION` uses `sync`: the application reads the file on each request to `/version`, so copying is enough and nothing restarts.
- `sim/brewbase_sim.py` uses `sync+restart`: Python loads the module at start-up and does not reload it, so a new process is needed.
- `sim/Dockerfile` uses `rebuild`: a Dockerfile change alters the image (packages, user, files), which only a rebuild and recreate can apply.

## Expected evidence

- `docker compose config --services` lists eight names (the seven components plus `migrate`) and not `psql`; with `--profile tools` it lists nine, including `psql`.
- `docker compose -f compose.yaml config` shows no `published:` entry; plain `docker compose config` shows `published: "8080"`.
- Watch demonstration: `/api/version` returns the new value within the 30 second bound, and `docker compose ps -q orders-api` prints the same id before and after.
- CI run: three tests `ok`, `exit code: 0`; with `-e BASE_URL=http://nowhere` the run fails and the exit code is non-zero (typically 1).
- `docker inspect` of an API container shows `DB_PASSWORD_FILE=/run/secrets/db_password` and no password value; `grep -R lab-only-db-password` in the three files finds nothing.

(All shapes are illustrative until run on a machine with Docker.)

## Marking notes

| Criterion | Marks |
|---|---|
| Base file has no ports and no literal password; secret defined and used by the right services | 3 |
| Override holds the port and three correct watch rules with reasons | 3 |
| Tools profile works as specified (`config --services` with and without the profile) | 1 |
| CI file works; exit code 0 for success and non-zero for a deliberately wrong target | 3 |
| Watch demonstration with unchanged container id | 2 |
| `RENDERED.md` with both views, no secret values, correct explanation of differences | 2 |

Common deductions: leaving `ports` in the base file (the CI view then publishes a port), a `rebuild` action on a file that only needs `sync`, putting the secret in `environment:` as well, forgetting `down -v` after switching to the secret (symptom: password authentication failed), a CI job that omits `-f` and so picks up the override, and a `RENDERED.md` that contains a secret value.
