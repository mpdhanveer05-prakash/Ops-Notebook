# C12-L04 Container lifecycle, signals and the docker CLI: knowledge check answers

1. **c) 137.** 137 = 128 + 9, SIGKILL. 143 is SIGTERM (128 + 15), which is what an application shows when it is terminated by SIGTERM; 0 and 1 are program-chosen exit codes.

2. **b) `CMD ["node", "server.js"]`.** Exec form starts `node` directly as PID 1. (a) and (c) are shell form: `/bin/sh -c` is PID 1. (d) `RUN` executes at build time, not when the container starts.

3. In a PID namespace the first process is PID 1, which the kernel protects: a signal that PID 1 has not installed a handler for is not given its default action when it is sent from outside the namespace, so SIGTERM is ignored. On a laptop the program is an ordinary process, and the default action for SIGTERM (terminate) applies. SIGKILL cannot be ignored, so Docker sends it after the grace period. The fix is a SIGTERM handler in the program, or an init such as tini (`--init`) as PID 1.

4. `on-failure:3`: restart only on a non-zero exit, at most three times; suitable for jobs that may fail transiently and should then give up. `always`: restart whatever the exit code, including at daemon start (and a container stopped by hand returns when the daemon restarts). `unless-stopped`: like `always` but respects a manual stop across daemon restarts. A long-running Brewbase worker: `unless-stopped` (on a single host). A one-off migration job: no restart policy (or `on-failure:N` if it must retry), plus `--rm` if you do not need to inspect it afterwards, because restarting a migration forever could repeat damage.

5. Three commands: `docker top orders` (shows PID 1: if it is `/bin/sh -c ...` the command is in shell form); `docker inspect --format '{{.Config.Entrypoint}} {{.Config.Cmd}}' orders` (shows whether the command is a JSON array or a shell string); `docker logs --tail 20 orders` (shows whether the application logged any shutdown message, which tells you whether it ever received SIGTERM); or `docker kill -s TERM orders` followed by `docker ps` to see whether it reacts. Also `docker inspect --format '{{.State.OOMKilled}}' orders` to rule out an OOM kill. Conclusion pattern: 10 seconds plus exit 137 means SIGKILL after an ignored SIGTERM.

6. Docker's default `json-file` logging driver stores everything the container writes to stdout and stderr in a file under `/var/lib/docker/containers/<id>/` with no size limit and no rotation. A chatty application, or a crash loop that restarts and logs each time, fills the disk even though the container's writable layer is empty. Prevent it with `--log-opt max-size=10m --log-opt max-file=3`, daemon-wide defaults in `/etc/docker/daemon.json`, a different logging driver, and by fixing the noisy log source.

7. Run: `docker run -d --init --name napper --restart on-failure:2 -e STAGE=test alpine sleep 300`. Show the policy: `docker inspect --format '{{.HostConfig.RestartPolicy.Name}}:{{.HostConfig.RestartPolicy.MaximumRetryCount}}' napper`. Stop: `docker stop -t 3 napper`.

8. `docker inspect --format 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' worker`

9. `docker container prune` deletes all stopped containers (and their writable layers and logs). `docker image prune` deletes dangling images only (untagged), or with `-a` all images not used by a container; images can be pulled again. `docker system prune --volumes` deletes stopped containers, unused networks, dangling images, build cache **and unused volumes**. Volumes hold persistent data such as database files that cannot be re-downloaded, so the volume option carries the most risk of permanent data loss; a volume that is not attached to any container right now may still be your only copy of the data.
