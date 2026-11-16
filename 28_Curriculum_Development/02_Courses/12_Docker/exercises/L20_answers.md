# C12-L20 Operating a container host and the road to orchestration: knowledge check answers

1. **c) There is no limit.** `json-file` rolls its file only if `max-size` is set (with `max-file`); by default the file grows without bound. The `local` driver is the one that rotates by default. Memory limits do not affect log size.

2. **b).** A container's logging configuration is fixed when it is created. A daemon-wide default applies to containers created afterwards, so existing containers must be recreated (`docker rm -f` and run again, or `docker compose up -d --force-recreate`) to pick up the new options.

3. `live-restore: true` keeps running containers alive while the Docker daemon is stopped or restarted (for an upgrade or a configuration change), and the restarted daemon reattaches to them. Cautions (any two): it does not work with Swarm mode; some daemon option changes still need containers to be recreated; during the downtime you cannot manage containers and their log collection through the daemon may be interrupted; it is an operational aid, not high availability, because the host itself remains a single point of failure; it must be enabled in the running daemon and tested.

4. The unreported space is probably in the container logs (the default `json-file` driver stores one file per container under `/var/lib/docker/containers/`), which `docker system df` does not include. Total Docker use shown is about 13.4 GB, so roughly 45 GB (98 percent of 60 GB, minus 13.4 GB) is elsewhere. Look: `du -xh --max-depth=2 /var/lib/docker | sort -h | tail`, `ls -lhS /var/lib/docker/containers/*/*-json.log`, and also other filesystem users (`du -xh / --max-depth=1`, journal size, application files, deleted-but-open files with `lsof +L1`). Also check inodes with `df -i`.

5. `--volumes` (and `docker volume prune -a`) delete volumes that no running container uses, including the named volume of a stopped database container; `-a` also removes every unused image (a later start pulls again and may hit pull limits); stopped containers lose their writable layer and logs, which you may need for diagnosis. Safer order: (1) list: `docker system df -v`, `docker volume ls`; (2) `docker image prune` (dangling); (3) `docker builder prune` (optionally with `--filter until=`); (4) `truncate -s 0` on the offending log file; (5) `docker container prune` after checking the stopped containers; (6) `docker image prune -a --filter until=...`; (7) volumes only by name, after a backup and a check that nothing needs them. Then fix the cause (rotation and limits).

6. Likely cause: boot ordering. After the reboot the daemon restarts containers with restart policies in no guaranteed order; the API starts before the database is ready, fails, exits and is restarted until the database is up, and the worker has no retry logic, so it never recovers. `depends_on` with `condition: service_healthy` orders services only when Compose itself runs `up`; it is not honoured when the daemon restarts containers by itself. Fixes (any two): make the applications retry their dependencies with backoff; start the stack through a systemd unit that runs `docker compose up -d --wait`; add health checks and rely on `--wait`; use `restart: on-failure` with limits for services that should not loop forever.

7. Steps: (1) run a reverse proxy that owns the published ports and forwards to the service by name; (2) start the new version beside the old one under a new name, unpublished; (3) wait until its health check reports healthy; (4) switch the proxy's upstream to the new one and reload it; (5) observe, then remove the old container (roll back by switching the upstream again). Limits (any three): manual or self-scripted with no safety net; one host remains a single point of failure; you must operate and configure the proxy; no automatic rollback on failure or rollout history; no surge and unavailability controls; database changes must work with both versions; it scales only to one host's resources.

8. 2 MB per hour x 24 hours x 30 days = 1,440 MB, about 1.4 GB, and it keeps growing at the same rate. With `max-size=10m` and `max-file=3` the worst case is 3 x 10 MB = 30 MB. At 2 MB per hour that is about 15 hours of history (30 / 2), so you can read back about the last 15 hours; for longer retention send logs to a collector or the journal. (A little more than 30 MB can be on disk at the moment of rotation; "about 30 MB" is the expected answer.)

9. `/etc/docker/daemon.json`:
   ```json
   {
     "log-driver": "json-file",
     "log-opts": { "max-size": "10m", "max-file": "3" },
     "live-restore": true,
     "builder": { "gc": { "enabled": true, "defaultKeepStorage": "20GB" } }
   }
   ```
   Before: `sudo dockerd --validate --config-file=/etc/docker/daemon.json` (and keep a copy of the old file). After: `sudo systemctl restart docker`, then `docker info --format 'logging={{.LoggingDriver}} live-restore={{.LiveRestoreEnabled}}'`, and create a new container and check `docker inspect --format '{{.HostConfig.LogConfig}}'` on it. (Accept `systemctl reload docker` for `live-restore` alone; the logging defaults need a restart.)

10. Questions to ask: What happens to the business if the VM is down for an hour, and is that acceptable (availability and the objective)? Is a short gap during deploys acceptable? Does the workload fit one VM with headroom, and is growth expected? How many teams deploy, and do they need self-service and policy? Does the team have the time and skill to operate a cluster, or would a managed service fit? Seven services on one VM with nightly backups and a tested restore, one small team and no objective requiring survival of a host loss: "stay on one operated host" is right, with the operations checklist (rotation, live-restore, monitoring, pruning, spare host). A named criterion that is not met is the reason to move; wanting "to be like the big companies" is not.
