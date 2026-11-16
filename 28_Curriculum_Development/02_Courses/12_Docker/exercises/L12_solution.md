# C12-L12 Persist, back up and restore the Brewbase database: reference solution and marking notes

`labs/LAB12_Persist_Back_Up_And_Restore_The_Brewbase_Database/solution.sh` performs the whole lab. The scripts passed `bash -n` but were not run against Docker during authoring; verify on your machine.

## Reference sequence

```bash
docker volume create c12l12-pgdata
# start postgres:17.2 with the volume and the seed file; count rows -> 25
docker rm -f c12l12-db
# start postgres:17 with the same volume; the init script does not run again; count -> 25
docker stop c12l12-db
docker run --rm -v c12l12-pgdata:/data:ro -v "$HOME/c12-lab12/backup:/backup" alpine tar czf /backup/pgdata.tgz -C /data .
docker rm -f c12l12-db
docker volume rm c12l12-pgdata
docker volume create c12l12-pgdata
docker run --rm -v c12l12-pgdata:/data -v "$HOME/c12-lab12/backup:/backup:ro" alpine tar xzf /backup/pgdata.tgz -C /data
# start postgres:17 again; count -> 25
chmod 755 ~/c12-lab12/config && chmod 644 ~/c12-lab12/config/app.conf
docker run --rm --user 10001:10001 -v ~/c12-lab12/config:/config:ro alpine cat /config/app.conf
```

Expected evidence: three counts of `25`; `tar tzf` lists `./PG_VERSION`; `docker volume ls` shows the volume before the deletion, not after it, and again after the restore; the last command prints the two configuration lines; `touch /config/x` fails with `Read-only file system`.

## Why each step is safe or unsafe

| Command | Effect | Safe because / unsafe unless |
|---|---|---|
| `docker rm -f c12l12-db` | Deletes the container and its writable layer | Safe: the data is in the named volume |
| `docker volume rm c12l12-pgdata` | Deletes the data permanently | Safe only because a tested archive exists and the database was stopped when it was made |
| `docker compose down -v` / `docker volume prune -a` | Delete named volumes (a project's volumes, or all unused ones) | Unsafe on anything with state unless backups exist; "unused" includes a stopped, removed database |

## Marking notes

| Criterion | Evidence | Marks |
|---|---|---|
| Named volume, database survives container replacement | Mount output with `"Type":"volume"`, counts 25 and 25 | 2 |
| Backup is a valid archive of the data directory | `tar tzf` shows `PG_VERSION` | 1 |
| Restore after deleting the volume gives 25 rows | Third count, `docker volume ls` before/after | 2 |
| Backup was made consistently | Evidence that the database was stopped (or `pg_dump` used) | 1 |
| Config readable by uid 10001, still read-only, without 777 or root | Command output and `ls -ln` | 2 |
| Paragraph on the dangerous commands | Names the three commands with reasons | 2 |

Full marks require all. Common deductions: backing up while the database runs, starting the restored volume with another major version, fixing the config by `chmod 777`, running the config test as root so it "works", leaving the container or volume behind (run `cleanup.sh`).

## Model answer for the paragraph (about 110 words)

`docker rm -f c12l12-db` could have destroyed the data if it had lived in the container's writable layer; it did not, because the database directory was a named volume. `docker volume rm c12l12-pgdata` really did destroy the live data; it was safe only because I had stopped the database, made an archive, checked that it contains `PG_VERSION`, and planned to restore and count the rows. A cleanup command such as `docker volume prune -a` or `docker compose down -v` would also have deleted the volume once no container referenced it; I did not use them, and in a real runbook I would forbid them on hosts that hold state unless a fresh backup exists.
