# C12-LAB12 Persist, back up and restore the Brewbase database

> Lesson: [C12-L12 Volumes, bind mounts and tmpfs](../../lessons/L12_Volumes_Bind_Mounts_And_Tmpfs_Keeping_Data_And_Configuration.md) · Tier: `local-containers` · Cost: free · About 60 minutes · Status: draft, not yet run with Docker

## Objective

Run PostgreSQL with a named volume and seed data, replace the container with a newer patch version of the image, back up the volume with a throwaway container and `tar`, delete the volume, restore it and prove the row count is identical. Then mount a host configuration directory read-only into a non-root container and fix the resulting permission error.

## Environment and cost

Ubuntu Server 24.04 (VM, WSL2 or native) with Docker Engine; images `postgres:17.2`, `postgres:17` and `alpine` from Docker Hub. No accounts, free. The 25 order rows are invented teaching data.

## Prerequisites

C12-L12 sections 1 to 8 and C12-L11 (you can run and inspect containers). Know your own user id: `id -u`.

## Tools and versions

`docker version` (record it), `tar`. Note on versions: PostgreSQL 18 and newer official images changed where the data directory lives inside the image (the volume is mounted one level higher). This lab stays on major version 17 so that `/var/lib/postgresql/data` is the right mount point; the lesson explains the difference.

## What you will build

```text
named volume c12l12-pgdata  <-- postgres:17.2 (container 1)
                            <-- postgres:17   (container 2, same data)
~/c12-lab12/backup/pgdata.tgz   <-- tar of the volume, made by a throwaway alpine container
~/c12-lab12/config/app.conf     <-- bind-mounted read-only into a container running as uid 10001
```

## Steps

Part A: the database.

1. Prepare: `bash setup.sh` (creates `~/c12-lab12`, nothing runs yet), then `cd ~/c12-lab12`.
2. Create the volume and start PostgreSQL 17.2. The seed file is mounted into the image's init directory, which runs only when the data directory is empty.
   ```bash
   docker volume create c12l12-pgdata
   docker run -d --name c12l12-db -e POSTGRES_USER=brewbase -e POSTGRES_PASSWORD=lab-only-password \
     -e POSTGRES_DB=brewbase -v c12l12-pgdata:/var/lib/postgresql/data \
     -v "$PWD/seed.sql:/docker-entrypoint-initdb.d/10-seed.sql:ro" postgres:17.2
   docker logs -f c12l12-db      # wait for "database system is ready to accept connections", then Ctrl+C
   docker exec c12l12-db psql -U brewbase -d brewbase -tAc 'SELECT count(*) FROM orders'
   ```
   Expected: `25`. Write the number down.
3. Replace the container with the newer patch version: remove the container, keep the volume, start `postgres:17` with the same options.
   ```bash
   docker rm -f c12l12-db
   # run the same docker run command with postgres:17 at the end
   ```
   Expected: still `25`. In `docker logs c12l12-db` the init scripts are **not** run again. Why not? (Answer in the lesson, section 5.)
4. Back up. A file-level copy of a live database can be inconsistent, so stop it first.
   ```bash
   docker stop c12l12-db
   docker run --rm -v c12l12-pgdata:/data:ro -v "$PWD/backup:/backup" alpine tar czf /backup/pgdata.tgz -C /data .
   tar tzf backup/pgdata.tgz | head
   ```
   Expected: the listing includes `./PG_VERSION`.
5. Disaster: `docker rm -f c12l12-db && docker volume rm c12l12-pgdata`. Confirm with `docker volume ls`.
6. Restore into a new volume with a throwaway container, start PostgreSQL again and count rows.
   ```bash
   docker volume create c12l12-pgdata
   docker run --rm -v c12l12-pgdata:/data -v "$PWD/backup:/backup:ro" alpine tar xzf /backup/pgdata.tgz -C /data
   # start postgres:17 as before (the seed mount is harmless: the data directory is not empty)
   ```
   Expected: `25` again. Record the three counts in `~/c12-lab12/evidence.txt`.

Part B: bind mount, non-root, permissions.

7. Try to read the config as a non-root user through a read-only bind mount.
   ```bash
   docker run --rm --user 10001:10001 -v "$PWD/config:/config:ro" alpine cat /config/app.conf
   ```
   Expected at first: `cat: can't open '/config/app.conf': Permission denied`.
8. Find out why (`ls -ld config config/app.conf`, `id -u`) and fix it **on the host** without making the files writable by everyone and without running the container as root. Re-run step 7: the two lines of configuration appear. Then prove the mount is read-only: `docker run --rm --user 10001:10001 -v "$PWD/config:/config:ro" alpine touch /config/x` must fail.

## Validation

```bash
bash check.sh
```

Checks the volume exists, the container runs a newer image than `postgres:17.2`, the table has 25 rows, the backup archive contains `PG_VERSION`, uid 10001 can read the config and cannot write to it.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Error response ... manifest for postgres:17.2 not found` | Tag unavailable on your registry mirror | Choose another 17.x patch tag as the "old" version; the idea is the same |
| `psql: ... the database system is starting up` | Server not ready yet | Wait and retry; read `docker logs` |
| Container exits at once: `initdb: error: directory ... exists but is not empty` | Volume mounted at the wrong path for your image version | Check the image's documented data directory (version 17: `/var/lib/postgresql/data`) |
| Row count 0 after restore | Archive was made from the wrong path or an empty volume | `tar tzf` the archive; it must contain `PG_VERSION` at its top level |
| `Permission denied` persists after chmod | A parent directory blocks traversal | Every directory on the path needs the execute bit for others |
| On SELinux hosts: `Permission denied` although modes are right | Missing label | Add `:z` (shared) or `:Z` (private) to the bind mount |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Repeat the backup without stopping the database using `pg_dump` and compare the approach with the tar backup.
- Run `docker volume ls -f dangling=true` and describe what `docker volume prune` would delete before you run it.
- Replace the named volume with a bind mount to `~/c12-lab12/pgdata` and resolve the ownership problem that appears.
