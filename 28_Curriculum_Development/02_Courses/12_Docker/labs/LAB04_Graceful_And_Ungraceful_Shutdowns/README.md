# C12-LAB04 Graceful and ungraceful shutdowns

> Lesson: [C12-L04 Container lifecycle, signals and the docker CLI](../../lessons/L04_Container_Lifecycle_Signals_And_The_Docker_CLI.md) · Tier: `local-containers` · Cost: free · About 45 to 60 minutes · Status: draft

## Objective

Measure how long `docker stop` takes for a Node.js server started in shell form, in exec form with a SIGTERM handler, and in shell form with `--init`; explain the difference through PID 1 and signals; extract exit codes and restart counts with `docker inspect --format`.

## Environment and cost

Any Linux host with Docker Engine usable by your user (Ubuntu 24.04 recommended; Docker Desktop, Rancher Desktop, Colima also work). Internet access to pull `node:24-alpine` and `alpine` (anonymous pull limits apply, C12-L05; if the tag is gone, set `NODE_IMAGE` to the current Node.js LTS Alpine tag). Free.

**Honest status:** `lint_dockerfile.py` and the static checks were run offline; `server.js` was syntax-checked with Node.js. The image builds, the stop timings and the signal behaviour were **not** run by the author, who had no Docker host. The numbers in this README come from Docker's documented 10 second default grace period, not from measurements. Your own measurements are the deliverable.

## Prerequisites

C12-L04 read; C12-L01.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Docker Engine | current stable | record `docker version` |
| node:24-alpine | tag, check Docker Hub for the current LTS | base image |
| Python 3 | 3.8+ | offline Dockerfile linter |
| bash, awk, date | Ubuntu 24.04 | the timing script uses `date +%s.%N` |

## What you will build (sketch)

```text
c12-lab04:shell   CMD node server.js; echo ...   -> sh is PID 1  -> stop ~ grace period, exit 137
c12-lab04:exec    CMD ["node","server.js"]       -> node PID 1 with SIGTERM handler -> fast, exit 0
c12-lab04:shell + --init                         -> tini PID 1 -> fast
alpine sh -c 'exit 3' --restart on-failure:2     -> RestartCount 2, exit 3
```

## Steps

1. `bash setup.sh`, then `cd ~/c12-lab04`.
2. **Lint first (no Docker):** `python3 lint_dockerfile.py Dockerfile.shell Dockerfile.exec`. Expected: one finding for `Dockerfile.shell` (shell-form `CMD`), none for `Dockerfile.exec`; exit status 1 overall.
3. **Build:**
   ```bash
   docker build -f Dockerfile.shell -t c12-lab04:shell .
   docker build -f Dockerfile.exec  -t c12-lab04:exec  .
   ```
4. **Look at PID 1:** `docker run -d --name c12-lab04-look c12-lab04:shell`, then `docker top c12-lab04-look`. Expected: `/bin/sh -c node server.js; echo "server exited"` with `node server.js` as its child. Remove it: `docker rm -f c12-lab04-look`.
5. **Measure** (the script prints `label,seconds,exit_code`):
   ```bash
   ./measure_stop.sh shell     c12-lab04:shell
   ./measure_stop.sh exec      c12-lab04:exec
   ./measure_stop.sh shellinit c12-lab04:shell --init
   ```
   Repeat each a few times and record a typical value. Expect the shell variant near the 10 second grace period with exit code 137, and the other two well under 3 seconds (the init variant's exit code is usually 143).
6. **Crash loop and inspect:**
   ```bash
   docker run -d --name c12-lab04-crash --restart on-failure:2 alpine sh -c 'echo failing; exit 3'
   sleep 5
   docker inspect --format 'status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}' c12-lab04-crash
   docker logs c12-lab04-crash
   ```
   Expected: `status=exited exit=3 restarts=2` and three `failing` lines.
7. **Record** your values in `results.txt` (keys: `shell_stop_seconds`, `shell_exit_code`, `exec_stop_seconds`, `exec_exit_code`, `init_stop_seconds`, `init_exit_code`, `restart_count`, `crash_exit_code`).
8. **Explain** in `explanation.md` (80 to 200 words): why the shell variant took the grace period, why the exec variant did not, what `--init` changed, and which fix you choose for `orders-api`. Use the terms PID 1, SIGTERM and SIGKILL.
9. `bash check.sh` (from the lab folder, not `~/c12-lab04`), then `bash cleanup.sh` and `bash check.sh --cleaned`.

`bash solution.sh` performs steps 3 to 8; use it after your own attempt.

## Validation

`check.sh` lints both Dockerfiles (exec form must pass, shell form must be flagged), checks that your numbers follow the pattern (shell at least `GRACE - 1` seconds, default 10; exec and init under 3 seconds), that the exit codes are 137 and 0, that `init_exit_code` is an integer, that `restart_count` is 2 and `crash_exit_code` is 3, and that `explanation.md` has 80 to 220 words and mentions PID 1, SIGTERM and SIGKILL. It does not judge the quality of the explanation; use the rubric in `exercises/L04_solution.md`. Set `GRACE` if you changed the stop timeout.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Shell variant stops fast | The shell replaced itself with node, or the trailing command was removed | Keep `; echo "server exited"` in `Dockerfile.shell`; check with `docker top` |
| Exec variant takes 10 s | Handler disabled (`HANDLE_SIGTERM=0`) or an old image | Rebuild; check the log for `SIGTERM received` |
| `measure_stop.sh` says container name in use | Leftover from an earlier run | `docker rm -f c12-lab04-<label>` |
| `restart_count` is 0 or 1 | You read it before the policy finished | Wait a few seconds and read again |
| `pull access denied` or rate-limit message | Anonymous pull limit | Wait, or log in to Docker Hub (free account), see C12-L05 |
| `date: illegal option` | macOS `date` has no `%N` | Use GNU date (`gdate` from coreutils) or run on Linux |

## Cleanup

`bash cleanup.sh` removes `c12-lab04-*` containers, the two `c12-lab04` images and `~/c12-lab04`. It does not touch other containers or images (the base images `node` and `alpine` stay).

## Stretch goals

- Add `-e HANDLE_SIGTERM=0` to the exec variant and measure it: it should behave like the shell variant.
- Use `docker stop -t 2` on the shell variant and compare.
- Send `docker kill -s TERM` and `docker kill -s KILL` manually and compare the exit codes.
- Replace the handler with `STOPSIGNAL SIGINT` in the Dockerfile and a `SIGINT` handler.
