# C12-L14 A dev loop and a CI test run from the same stack: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: splitting the base and the override</summary>

Remove the `ports:` entry of `web` from `compose.yaml` and put it in `compose.override.yaml` under `services: web: ports:`. Run `docker compose config` and check that the merged result still publishes `8080`, then `docker compose -f compose.yaml config` and check that it publishes nothing. If the second command still shows a published port, a `ports` entry remains in the base file.
</details>

<details>
<summary>Hint 2: the watch rules</summary>

Under `services: orders-api:` write `develop:` then `watch:` and a list of three items, each with `action`, `path` and (for sync actions) `target`. `./sim/VERSION` goes to `/app/VERSION` with `sync`; `./sim/brewbase_sim.py` goes to `/app/brewbase_sim.py` with `sync+restart`; `./sim/Dockerfile` has `action: rebuild` and needs no target. The service must have a `build:` section (it has one through the shared anchor).
</details>

<details>
<summary>Hint 3: the tools profile</summary>

A service in `compose.yaml` with `profiles: [tools]`, the `postgres:17` image, and an entrypoint that starts `psql` against host `postgres`. Passing the password to `psql` needs a variable named `PGPASSWORD`; read it from the secret file inside the container with a short `sh -c` entrypoint (`PGPASSWORD="$$(cat /run/secrets/db_password)" exec psql ...`). In a Compose file a literal dollar sign is written `$$`.
</details>

<details>
<summary>Hint 4: the secret</summary>

Three edits: a top-level `secrets:` block with `db_password` and `file: ./secrets/db_password.txt`; `secrets: [db_password]` on every service that needs it (postgres, migrate, orders-api, worker, psql); and the variables `POSTGRES_PASSWORD_FILE` (for postgres) and `DB_PASSWORD_FILE` (for the stand-ins), both set to `/run/secrets/db_password`. Delete the old literal password entries completely, then `docker compose down -v` before starting, because the old volume remembers the old password.
</details>

<details>
<summary>Hint 5: the CI file and its exit code</summary>

`compose.ci.yaml` only needs the `tests` service (see section 4.9 and the lab README for the keys). Run it with both files: `docker compose -f compose.yaml -f compose.ci.yaml run --rm tests`. The exit code is in `$?` immediately afterwards; save it before running anything else. If `tests` cannot reach `web`, check that it is on the `edge` network and that `BASE_URL` is `http://web` (the service name, no port because nginx listens on 80 inside the network).
</details>

<details>
<summary>Hint 6: the watch demonstration</summary>

Terminal 1: `docker compose watch --no-up`. Terminal 2: `docker compose ps -q orders-api`, then `echo "dev-1" > sim/VERSION`, then `curl -s localhost:8080/api/version` until it shows `dev-1`, then `docker compose ps -q orders-api` again. Both container ids should be identical. If the value never changes, read the output of terminal 1: it names the path it watches.
</details>

<details>
<summary>Hint 7: `RENDERED.md`</summary>

Run `docker compose config > dev.txt` and `docker compose -f compose.yaml -f compose.ci.yaml config > ci.txt`, then `diff dev.txt ci.txt`. The differences you should explain are the published port, the watch section and the extra `tests` service. Check with `grep` that neither file contains the password text itself.
</details>
