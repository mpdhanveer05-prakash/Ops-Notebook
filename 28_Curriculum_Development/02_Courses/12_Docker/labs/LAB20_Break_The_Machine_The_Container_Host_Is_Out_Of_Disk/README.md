# C12-LAB20: Break the machine: the container host is out of disk

## Objective

A Brewbase host is full: new deployments fail with `no space left on device`. Find what filled the disk, recover **without losing the database volume**, configure log rotation and `live-restore`, recreate the offending container, and document how to prevent a repeat.

## Environment and cost

- Tier: local-vm. Cost: free. Public image `docker.io/library/busybox:1.36`; no accounts.
- A **disposable Ubuntu 24.04 VM** with Docker Engine (`docker` and `dockerd`), root access, `e2fsprogs` and 2 GB of free disk. Do not run on a machine you care about.
- The lab never touches your real Docker: it loop-mounts a **1 GiB ext4 file** at `/mnt/c12lab20` and starts a **second Docker daemon** on it, with its own socket `/run/c12lab20/docker.sock`, config `/etc/c12lab20/daemon.json` and no network bridge. Use it with `export DOCKER_HOST=unix:///run/c12lab20/docker.sock`.
- Time: 75 to 100 minutes.

## Status

Automation level `partial`. The scripts are syntax-checked and the JSON they write was parsed; they have **not been run on a VM**. How fast the worker fills the disk, and the exact error messages, depend on the VM. Please report differences.

## Prerequisites

C12-L19, C12-L15 and the L20 lesson text.

## What you will build

A recovered lab host: more than 30 percent free, `daemon.json` with rotation and live-restore, a recreated `worker` with rotation options, an intact `pgdata` volume, and `/var/lib/c12lab20/PREVENTION.md`.

## Steps

1. Create the broken host (as root).

   ```bash
   sudo bash setup.sh
   export DOCKER_HOST=unix:///run/c12lab20/docker.sock
   df -h /mnt/c12lab20
   docker run --rm --network none docker.io/library/busybox:1.36 true
   ```

   Expected: setup ends with `setup: done. Lab filesystem /mnt/c12lab20 is NN percent used.` (NN is 80 or more). The `df` line shows a nearly full filesystem. The `docker run` fails or is slow because the daemon cannot write (look for `no space left on device`). If it still works, the disk is not quite full: use `check.sh` as the judge, not this command.

2. Diagnose. Find the three consumers with real commands, not guesses:

   ```bash
   docker system df
   docker system df -v | head -n 40
   sudo ls -lhS /mnt/c12lab20/docker/containers/*/*-json.log | head
   docker volume ls
   ```

   Which row of `docker system df` explains little of the usage? Where are the logs? Which volume must **not** be removed?

3. Free space safely, from the safest action to the riskiest:

   - dangling images: `docker image prune`
   - build cache: `docker builder prune`
   - the worker's log file: `truncate -s 0 "$(docker inspect --format '{{.LogPath}}' worker)"`

   Do **not** run `docker system prune --volumes` or `docker volume prune -a`. Check `df -h /mnt/c12lab20` after each step.

4. Configure the lab daemon. Edit `/etc/c12lab20/daemon.json` (keep the keys that are already there) to add `log-driver`, `log-opts` with `max-size` and `max-file`, and `live-restore: true`. Validate, then restart:

   ```bash
   sudo dockerd --validate --config-file=/etc/c12lab20/daemon.json
   sudo bash /var/lib/c12lab20/dockerd.sh restart
   docker info --format 'logging={{.LoggingDriver}} live-restore={{.LiveRestoreEnabled}}'
   ```

   Expected: `configuration OK`, then `live-restore=true`.

5. The daemon default applies to **new** containers only. Check the old one, then recreate it:

   ```bash
   docker inspect --format '{{.HostConfig.LogConfig}}' worker
   docker rm -f worker
   docker run -d --name worker --network none docker.io/library/busybox:1.36 sh -c 'while true; do echo "event"; sleep 1; done'
   docker inspect --format '{{.HostConfig.LogConfig}}' worker
   ```

   Expected: the second inspect shows `max-size` and `max-file` options. (Any command that keeps the container running is fine for the recreated worker; the check only needs it running with rotation.)

6. Confirm the data: `docker run --rm --network none -v pgdata:/data docker.io/library/busybox:1.36 cat /data/brewbase.db-marker` prints `order 1042 CONFIRMED`.

7. Write `/var/lib/c12lab20/PREVENTION.md` (100 to 250 words): the three consumers and how you found and freed each, the prevention measures (rotation, build-cache limit, scheduled filtered prune, alert threshold, volume rule) and one sentence on whether this host is a candidate for an orchestrator.

8. Check.

   ```bash
   sudo bash check.sh
   ```

   Expected: all `PASS` and `ALL CHECKS PASSED`.

## Validation

`check.sh` verifies: the lab filesystem is at most 70 percent used; the lab daemon runs; `daemon.json` sets `log-opts` with `max-size` and `max-file`; live-restore is enabled in the running daemon; the `worker` is running and **its own** log configuration has `max-size`; the marker in the `pgdata` volume is intact; a new container can run; and `PREVENTION.md` has 100 to 400 words. Directly after `setup.sh` it **fails**.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh` stops at "lab daemon did not become ready" | The second dockerd could not start (a bad option, or an old containerd instance) | `tail /var/lib/c12lab20/dockerd.log`; run `sudo bash cleanup.sh` and retry |
| `Cannot connect to the Docker daemon` | `DOCKER_HOST` not exported in this shell | `export DOCKER_HOST=unix:///run/c12lab20/docker.sock` |
| You ran `docker ps` and see none of the lab containers | You are talking to the real daemon | Export `DOCKER_HOST` |
| Check says the worker lacks rotation options | It was created before the restart | Recreate it (`docker rm -f worker`, run again) |
| `dockerd --validate` complains about `hosts` or a flag | A key was given twice, or invalid JSON | Remove the duplicate; check commas |
| Free space still below 30 percent after pruning | The big log is still there, or the cache or images remain | Truncate the log; `docker builder prune -a`; `docker image prune -a` (this lab has no images you need to keep) |
| The marker is gone | The volume was pruned | Run `cleanup.sh` and start again; read the prune table in the lesson |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

Stops the lab daemon, unmounts the loop filesystem and deletes the disk file, the lab config and `/var/lib/c12lab20`.

## Stretch goals

- Switch the lab daemon's default driver to `local` and compare file layout under `containers/`.
- Reproduce the crash-loop log growth with `--restart always` and a failing command; watch `RestartCount`.
- Write the systemd unit that brings a Compose stack up with `docker compose up -d --wait` at boot and test with a reboot.
- Do the hand-made health-gated replacement of section 7.5 of the lesson on the lab daemon with a published port on a loopback address.
