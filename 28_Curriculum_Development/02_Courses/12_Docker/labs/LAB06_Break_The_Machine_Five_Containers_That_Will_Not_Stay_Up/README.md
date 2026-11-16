# C12-LAB06 Break the machine: five containers that will not stay up

> Lesson: C12-L06 Diagnosing containers that crash, exit or hang · Tier: `local-containers` · Cost: free · About 90 to 120 minutes · Status: draft

## Objective

A setup script starts five containers that fail in different ways. Diagnose each from symptoms with the triage sequence, fix it, and write an incident note. `check.sh` fails right after setup and passes when all five services are running and healthy.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine and the Compose v2 plugin (`docker compose`, not the retired `docker-compose`). Public images only: `alpine:3.20` and `python:3.12-alpine`. No accounts, no paid services, no secrets. About 300 MB of image downloads and under 100 MiB of RAM while running.

## Prerequisites

C12-L06 read (sections 4.2 to 4.7), and C12-L04 and C12-L05.

## Tools and versions

Docker Engine, Compose v2, Bash, `od`, `file`, `sudo` (for `dmesg` and `nsenter`). Record your versions with `docker version` and `docker compose version`. **Status of this lab:** the scripts were syntax-checked and their static checks (setup then check fails, solution then check passes) were run offline with Git Bash on Windows during authoring. They have **not** been run against a real Docker daemon, on Ubuntu 24.04 or in CI.

## What you will build

```text
~/c12-lab06/
  compose.yaml        the five-service project (name: c12-lab06)
  svc/<service>/      one Dockerfile and its files per service
  conf/app.conf/      a directory where a config file should be (fault 5)
  incident.md         YOU create this: five entries, each with symptom, evidence, cause, fix, prevention
```

Services: `missing-bin`, `crlf`, `oom`, `wrong-arch`, `conf-mount`. Their names are given; their faults are not.

## Steps

1. **Start the broken project.**

   ```bash
   bash setup.sh
   ```

   Expected: `Lab folder ready: /home/you/c12-lab06`, then image builds, then Compose output in which some containers start and some do not. `docker compose up` itself may report success even though containers exit, because it only starts them.

2. **Look at all five.**

   ```bash
   docker compose -f ~/c12-lab06/compose.yaml ps -a
   ```

   Note the status and exit code of each service. Group them.

3. **Triage each service in order**: `docker compose -f ~/c12-lab06/compose.yaml logs SERVICE`, then `docker inspect` for `State` (use `docker compose ps -aq SERVICE` to get the container ID), then `docker events --since 10m` or `sudo dmesg -T` where the log is empty. Do not read the files in `~/c12-lab06/svc/` yet; the evidence should tell you what to look for.

4. **Fix one at a time**, then apply with `docker compose -f ~/c12-lab06/compose.yaml up -d --build`. Check `docker compose ps` after each fix; a fixed service shows `healthy`.

5. **Practise the shell-less technique** on any running service: `docker run --rm --network container:$(docker compose -f ~/c12-lab06/compose.yaml ps -q missing-bin) nicolaka/netshoot ss -tlnp` (the service listens on nothing, so the output is short; the point is the method).

6. **Write `~/c12-lab06/incident.md`** with five entries as described in the lesson, section 12.

## Validation

```bash
bash check.sh
```

It checks, offline, that the five fixes are in place in the project files (the `CMD` path exists, no CRLF in the entrypoint, `mem_limit` at least 128 MiB, the copied file is not a foreign-architecture binary, `conf/app.conf` is a file with a `mode=` line). If Docker is available it also checks that every service is `running` and `healthy`. It does not read `incident.md`; a person or a reviewer does. Without Docker it prints a `SKIP` line and cannot confirm the runtime state.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh` says `LAB_DIR must end in c12-lab06` | You set `LAB_DIR` to another name | Use a folder named `c12-lab06` |
| Everything starts healthy after setup | The host runs foreign binaries through QEMU emulation, or a layer was cached from an earlier run | Run `docker compose down` and `setup.sh` again; the `wrong-arch` fault depends on there being no emulation for that architecture |
| `permission denied` removing `conf/app.conf` | Docker created it as root in your earlier attempt | `sudo rmdir ~/c12-lab06/conf/app.conf` |
| A fixed service is still `unhealthy` | The old image is still in use | `docker compose up -d --build --force-recreate SERVICE` |
| `docker compose` not found | Compose v1 or no plugin | Install the Compose v2 plugin; `docker-compose` v1 is retired |

## Cleanup

```bash
bash cleanup.sh
```

Stops the project, removes its images and deletes `~/c12-lab06`.

## Stretch goals

- Add `restart: on-failure:3` to one failing service and show with `docker inspect` how `RestartCount` hides the first error.
- Write a ten-line script that runs `triage.sh` from the lesson on every container in the project.
- Make the `conf-mount` service fail loudly at start by switching to the long syntax with `create_host_path: false`.
