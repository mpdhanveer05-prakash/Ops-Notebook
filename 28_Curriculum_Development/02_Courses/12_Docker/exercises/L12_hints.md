# C12-L12 Persist, back up and restore the Brewbase database: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: starting PostgreSQL with data that lasts</summary>

You need three things on the `docker run` line: the volume (`-v c12l12-pgdata:/var/lib/postgresql/data`, version 17 of the image), the three `POSTGRES_*` variables, and the seed file mounted read-only into `/docker-entrypoint-initdb.d`. Create the volume first with `docker volume create` so you control its name. Wait for the log line `database system is ready to accept connections` before you query.
</details>

<details>
<summary>Hint 2: the row count keeps failing</summary>

`psql` complaining `the database system is starting up` just means "wait". `relation "orders" does not exist` means the seed did not run: either the volume was not empty (an earlier attempt left data in it) or the seed file was not mounted. `docker volume rm` the volume and start again.
</details>

<details>
<summary>Hint 3: replacing the container</summary>

Remove the **container** (`docker rm -f c12l12-db`), not the volume, and start a new container with the same options and `postgres:17`. If the seed log line appears again you used a new volume by mistake.
</details>

<details>
<summary>Hint 4: the backup</summary>

Stop the database first. The backup container mounts the volume (read-only is enough) and a host directory, and runs `tar czf /backup/pgdata.tgz -C /data .` The `-C /data .` part makes the archive start at the contents of the volume; `tar tzf` on the host should list `./PG_VERSION` near the top.
</details>

<details>
<summary>Hint 5: the restore</summary>

Remove the container, then the volume. Create it again with the same name, extract with a root container (`tar xzf /backup/pgdata.tgz -C /data`), then start PostgreSQL with the same mount. Running the restore as a non-root user changes the file owners and PostgreSQL will refuse to start.
</details>

<details>
<summary>Hint 6: the permission error on the config</summary>

`ls -ld ~/c12-lab12/config ~/c12-lab12/config/app.conf` and compare the mode and the numeric owner (`ls -ln`) with `10001`, the user the container runs as. A directory needs the execute bit for the process to open files inside. Change the **host** modes; keep the container's `:ro`.
</details>

<details>
<summary>Hint 7: the "three dangerous commands" paragraph</summary>

Think of `docker rm -f` (protected by: the data was in a named volume, not in the container), `docker volume rm` (protected by: the backup archive and the restore test; unsafe without it), and a cleanup command such as `docker volume prune -a` or `docker compose down -v` (which delete named volumes and need a backup and a deliberate decision).
</details>
