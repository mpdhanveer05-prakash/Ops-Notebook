# C12-L20 The container host is out of disk: reference solution and marking notes

`labs/LAB20_Break_The_Machine_The_Container_Host_Is_Out_Of_Disk/solution.sh` applies this solution as root. The lab has **not been run on a VM** yet; the fill amounts and message wording depend on the machine.

## Diagnosis (what the learner should find)

| Consumer | How found | How freed |
|---|---|---|
| The chatty worker's `json-file` log (unrotated) | `ls -lhS /mnt/c12lab20/docker/containers/*/*-json.log`; `docker inspect --format '{{.LogPath}}' worker`; absent from `docker system df` | `truncate -s 0` on the log; later bounded by `log-opts` |
| Dangling images from repeated builds of `c12lab20/api:latest` | `docker system df -v` (images with `<none>` tags); `docker images -f dangling=true` | `docker image prune -f` |
| Build cache from the same builds | `docker system df` row **Build Cache** | `docker builder prune -af` |
| (Not to be touched) the `pgdata` volume | `docker volume ls`; it holds `brewbase.db-marker` | Kept: no `--volumes`, no `volume prune -a` |

## Configuration

```json
{
  "data-root": "/mnt/c12lab20/docker",
  "exec-root": "/run/c12lab20",
  "pidfile": "/run/c12lab20/docker.pid",
  "hosts": ["unix:///run/c12lab20/docker.sock"],
  "bridge": "none",
  "iptables": false,
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" },
  "live-restore": true,
  "builder": { "gc": { "enabled": true, "defaultKeepStorage": "200MB" } }
}
```

Validate with `dockerd --validate --config-file=/etc/c12lab20/daemon.json`; restart with `sudo bash /var/lib/c12lab20/dockerd.sh restart`; confirm with `docker info --format 'logging={{.LoggingDriver}} live-restore={{.LiveRestoreEnabled}}'`. Then **recreate the worker** (`docker rm -f worker`, run it again): the new container's `HostConfig.LogConfig.Config` contains `max-size: 10m` and `max-file: 3`.

## Expected final state

- `df -h /mnt/c12lab20` shows at most 70 percent used (more than 30 percent free).
- `docker run --rm -v pgdata:/data busybox cat /data/brewbase.db-marker` prints `order 1042 CONFIRMED`.
- `PREVENTION.md` (about 230 words in the reference) lists measures and answers the orchestrator question.

## Marking notes (20 points)

- 6 points: recovery: more than 30 percent free, volume intact (a deleted volume caps this section at 0 of 6 and the marker is lost).
- 4 points: diagnosis in `PREVENTION.md`: all three consumers named with a command that found each one, including that logs are missing from `docker system df`.
- 4 points: configuration: valid `daemon.json` with rotation and live-restore, applied by restart, and the worker recreated (shows understanding that defaults apply to new containers only).
- 4 points: prevention measures are specific (numbers for rotation, an alert threshold, a filtered prune schedule, a volume rule), not generic.
- 2 points: the orchestrator sentence uses at least two criteria from section 4.8 and reaches a defensible conclusion.

Common deductions: `docker system prune -a --volumes`; stopping the worker permanently instead of recreating it with rotation; editing the real `/etc/docker/daemon.json` instead of the lab file (a safety issue: ask them to revert it); a runbook that says "increase the disk" without finding the cause; claiming the orchestrator is needed because "that is what everyone uses".

## Teaching notes

The two surprises for most learners are that **logs are not in `docker system df`** and that a **daemon default does not retroactively change existing containers**. Ask them to predict, before step 5, what `docker inspect` will show for the old worker. The orchestrator question has no single right answer: the marks go to the use of criteria and to naming what would change the answer.
