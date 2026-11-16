# C12-L12 Volumes, bind mounts and tmpfs: knowledge check answers

1. **b.** The named volume `pgdata` lives outside the container's writable layer and survives `docker rm`. (a) would be true only without a volume, (c) is nonsense, since images are read-only, and (d) Docker never copies volume data to a home directory by itself.

2. **c.** The entrypoint initialises a database, and runs the init scripts, only when the data directory is empty. On an existing database the scripts are skipped, and `POSTGRES_PASSWORD` is ignored as well.

3. They mean the same when the host directory exists. They differ when it does **not**: with `-v`, Docker creates the missing host path as a root-owned directory and the container starts with an empty `/config` (a typo goes unnoticed); with `--mount type=bind`, a missing source is an error and nothing is created. Prefer `--mount`: errors are visible, the syntax names the type, and read-only is spelled out as `readonly`.

4. Correct fixes: (1) change the host permissions so the data is readable by the process: `chmod 755` on the directory and `chmod 644` on the files when the content is not secret, leaving the mount read-only; (2) for development, run with `--user "$(id -u):$(id -g)"` so the process uses the file owner's ids; (3) for a secret, deliver it as a Compose secret or tmpfs file with the right owner instead of a host directory. Fix to reject: `chmod 777` (or running the container as root or `--privileged`): it removes the protection for every user on the host (or for the host as a whole) and hides the real ownership problem. Credit any two correct fixes with a reason, and the rejection with a reason.

5. 134217728 / (1024 x 1024) = **128 MiB**. Writing 150 MiB into it fails once the 128 MiB limit is reached: the write returns `No space left on device`, and the application sees an I/O error for the data that does not fit. (The memory is charged to the container, so the limit also protects the host.)

6. To Docker, a volume is "unused" when **no container, running or stopped, references it**. If the database container has been stopped and removed (for example during a redeploy), its named volume is then "unused", and `docker volume prune -a` deletes the data permanently. Instead: name the volumes that matter and label them, run plain `docker volume prune` (anonymous volumes only in recent versions) after reading the list, keep tested backups, and monitor disk with `docker system df -v` rather than automating deletion of state.

7. Backup: `docker run --rm -v pgdata:/data:ro -v "$PWD/backup:/backup" alpine tar czf /backup/pgdata.tgz -C /data .` Restore: `docker volume create pgdata` then `docker run --rm -v pgdata:/data -v "$PWD/backup:/backup:ro" alpine tar xzf /backup/pgdata.tgz -C /data`. The backup is unsafe when the database is **running** and writing: the files can change during the copy and the restored data directory can be inconsistent. Stop the container first, or use `pg_dump`.

8. `sh: can't create /config/app.conf: Read-only file system`. The mount was declared `:ro`; the write fails whatever the file's mode on the host, and the host file is unchanged.

9. The probable cause is the SELinux label: the container's security context may not access the host directory's context, even though the ordinary permissions allow it. Add `:z` or `:Z` to the bind mount. `:z` relabels the content with a shared label so several containers can use it; `:Z` relabels it with a private label for this container only. Use them only on directories created for the purpose.

10. The data directory was created by the older major version; the file format differs between major versions, so a different major version refuses to start on it, which prevents silent corruption. A major upgrade is done with a dump and restore (`pg_dump` from the old container, restore into a new volume with the new version) or with `pg_upgrade`, after a tested backup. Patch updates within a major version do not need this.
