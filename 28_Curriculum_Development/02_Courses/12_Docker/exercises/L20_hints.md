# C12-L20 The container host is out of disk: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: use the right daemon</summary>

The lab host is a second daemon. If `docker ps` shows nothing you expect, you are talking to your real Docker. Run `export DOCKER_HOST=unix:///run/c12lab20/docker.sock` in every shell you use for the lab.
</details>

<details>
<summary>Hint 2: finding the big things</summary>

`docker system df -v` lists images, containers, volumes and cache records with sizes. It does **not** include container logs. For them, run `sudo ls -lhS /mnt/c12lab20/docker/containers/*/*-json.log` and look at the biggest file, or print a container's log path with `docker inspect --format '{{.LogPath}}' worker`.
</details>

<details>
<summary>Hint 3: freeing the log safely</summary>

You can empty a running container's log file without stopping the container: `sudo truncate -s 0 <path>`. The old lines are lost, but the container keeps writing and nothing else is affected. Removing the container would also remove the log, but the worker needs to be recreated anyway, after you fix the daemon default.
</details>

<details>
<summary>Hint 4: protect the volume</summary>

`docker volume ls` shows `pgdata`. No container uses it right now, so `docker volume prune -a` or `--volumes` would delete it. You do not need either command to reach 30 percent free: the log, the dangling images and the build cache are enough. If you are unsure whether a step is safe, run `docker volume ls` before and after it.
</details>

<details>
<summary>Hint 5: daemon.json</summary>

Keep every key already in `/etc/c12lab20/daemon.json` and add three more: `log-driver`, `log-opts` (an object with `max-size` and `max-file`), and `live-restore`. JSON does not allow comments or a trailing comma. Validate with `sudo dockerd --validate --config-file=...` before the restart: `sudo bash /var/lib/c12lab20/dockerd.sh restart`.
</details>

<details>
<summary>Hint 6: the check says the worker has no rotation options</summary>

The daemon default only applies to containers created after the change. Remove the worker and start a new one; then `docker inspect --format '{{.HostConfig.LogConfig}}' worker` shows the options.
</details>

<details>
<summary>Hint 7: PREVENTION.md</summary>

Three parts: the three consumers (what, how found, how freed); the measures (rotation default, build cache limit, scheduled prune with filters, alert at 70 to 80 percent, a rule that volumes are only pruned by name after a backup); one sentence on the orchestrator question using the criteria: availability, rollout gap, capacity, teams, skills.
</details>
