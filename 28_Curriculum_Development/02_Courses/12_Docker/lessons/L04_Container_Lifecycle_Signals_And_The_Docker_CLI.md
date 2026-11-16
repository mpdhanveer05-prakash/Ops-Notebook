---
id: C12-L04
course: C12
module: C12-M2
title: Container lifecycle, signals and the docker CLI
level: beginner
type: hands-on
estimated_minutes: 105
prerequisites: [C12-L01]
environment: local-containers
cost: "Free. Docker Engine on Ubuntu 24.04 (or Docker Desktop, Rancher Desktop, Colima); images from Docker Hub."
tools: ["Docker Engine with the Compose v2 and Buildx plugins", "Python 3 (offline Dockerfile linter)", "curl"]
diagrams: [C12-D05]
labs: [C12-LAB04]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Container lifecycle, signals and the docker CLI

## 1. Lesson introduction

During every Brewbase deployment the `orders-api` container takes exactly ten seconds to stop, and the log shows nothing happening during that time. Orders that were mid-flight when the stop began are lost. The team assumes Docker is slow. It is not: Docker sent a polite shutdown request, nobody was listening, and Docker waited its default ten seconds before forcing the process to die. The orders in flight never had a chance to finish.

This is one of the most common container problems and it is entirely about how a container's first process handles **signals**. In this lesson you will learn the whole container lifecycle: the flags that start a container, the states it passes through, how restart policies react to failure, and how `docker stop` really works. You will see why a Dockerfile line that looks harmless (`CMD node server.js`) changes the behaviour, and how to fix it. You will also learn the commands that inspect a running container and clean up after yourself without deleting something you need.

**The problem this lesson solves:** containers that start fine but stop slowly, drop in-flight work, leave zombies, restart in loops or fill the disk, because their lifecycle was never understood.

## 2. Prerequisites

- C12-L01: Docker Engine installed; `docker run`, `ps`, `stop`, `rm`; a container lives as long as its main process.
- Basic Linux signals from C02-L10 (SIGTERM, SIGKILL) is helpful; section 4.4 recaps what you need.
- For the lab: Docker Engine on Ubuntu 24.04, and internet access to pull `node:24-alpine` and `alpine`.

**Self-check:**

1. What does `docker run -d -p 8080:80 --name web nginx` do? (Starts NGINX in the background, publishes host port 8080 to container port 80, and names the container `web`.)
2. What happens to a container when its main process exits? (The container stops and stays as `Exited` until removed.)
3. Which signal cannot be caught or ignored by a normal process? (SIGKILL.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Run containers in detached, interactive and one-shot modes with environment variables, names, published ports and restart policies.
2. Explain how `stop` and `kill` deliver SIGTERM and SIGKILL to PID 1 and why shell-form entrypoints break graceful shutdown.
3. Inspect container state, logs, resource use and events with `docker inspect`, `logs`, `stats` and `events`.
4. Clean up containers, images, networks and build cache safely with prune commands.

## 4. Conceptual explanation

### 4.1 The flags you will use every day

`docker run IMAGE [COMMAND] [ARGS]` creates a container from an image and starts it. The options go **before** the image name; everything after the image name is the command, passed to the container.

| Flag | Meaning | Example |
|---|---|---|
| `-d` | Detached: run in the background, print the container ID | `docker run -d nginx` |
| `-it` | Interactive with a terminal: `-i` keeps stdin open, `-t` allocates a pseudo-terminal | `docker run -it alpine sh` |
| `--rm` | Remove the container automatically when it exits | `docker run --rm alpine echo hi` |
| `--name` | Give the container a unique name | `--name orders` |
| `-e KEY=value` | Set an environment variable | `-e NODE_ENV=production` |
| `-e KEY` | Pass the variable from your shell with the same name | `-e DB_PASSWORD` |
| `--env-file FILE` | Read `KEY=value` lines from a file | `--env-file ./orders.env` |
| `-p HOST:CONTAINER` | Publish a port | `-p 8080:3000` |
| `-w DIR` | Set the working directory inside | `-w /app` |
| `--entrypoint CMD` | Replace the image's entrypoint | `--entrypoint sh` |
| `--restart POLICY` | Restart policy (section 4.3) | `--restart unless-stopped` |
| `--init` | Run a tiny init program as PID 1 (section 4.4) | `--init` |

Three usage patterns follow from these flags:

- **Service:** `-d --name ... -p ... --restart ...` for something that should keep running.
- **One-shot tool:** `--rm` with a command, for a task that prints a result and ends.
- **Debug shell:** `-it --rm` with `sh` or `bash`, to look inside an image.

A detail about `--env-file`: each line is `KEY=value`, comments start with `#`, and the value is taken **literally**: quotes are not removed, so `KEY="abc"` gives the value `"abc"` including the quotes. Never put secrets in a file that is committed to Git (C12-L18 shows better ways).

### 4.2 Container states and transitions

A container is always in one **state**. Figure 1 shows how it moves between them.

```mermaid
%% C12-D05 Container lifecycle states and transitions
%% Used in: C12-L04. Alt text: A state diagram of a container. Created moves to running on start, running can be paused and unpaused, running moves to exited when its process ends or is stopped, a restart policy can move exited back through restarting to running, and exited moves to removed with docker rm.
stateDiagram-v2
    [*] --> created: docker create
    created --> running: docker start
    [*] --> running: docker run
    running --> paused: docker pause
    paused --> running: docker unpause
    running --> exited: process ends, docker stop, docker kill
    running --> restarting: process fails and a restart policy applies
    restarting --> running: restart succeeds
    exited --> running: docker start
    exited --> restarting: restart policy (on-failure, always, unless-stopped)
    exited --> [*]: docker rm
    running --> dead: removal failed (rare)
    dead --> [*]: cleaned up by hand
```

*Figure 1. Container lifecycle states and transitions.*

How to read it:

1. `docker create` prepares a container (state **created**); `docker start` starts it. `docker run` does both.
2. While **running**, a container can be **paused** (`docker pause` freezes its processes with the cgroup freezer; `unpause` resumes them).
3. When the main process ends, by itself, through `docker stop` or through `docker kill`, the container becomes **exited** and keeps its filesystem layer and logs.
4. If a restart policy applies, the container goes to **restarting** and back to **running**.
5. `docker rm` removes an exited container. A rare **dead** state means a removal failed part-way and needs manual cleanup. (Docker also reports **removing** while a removal is in progress.)

**Alt text:** States created, running, paused, restarting, exited and dead, with the commands that move a container between them.

`docker ps` shows only running containers; `docker ps -a` shows all states. The `STATUS` column reads like `Up 5 minutes`, `Exited (0) 2 minutes ago` or `Restarting (1) 3 seconds ago`; the number in brackets is the **exit code**.

### 4.3 Restart policies

A restart policy tells Docker what to do when the main process exits.

| Policy | Behaviour |
|---|---|
| `no` (default) | Never restart |
| `on-failure[:max]` | Restart only if the exit code is non-zero, at most `max` times if given |
| `always` | Always restart, including after the Docker daemon restarts; a container you stopped by hand is started again when the daemon restarts |
| `unless-stopped` | Like `always`, but a container you stopped by hand stays stopped after a daemon restart |

Two details prevent surprises. Docker waits between restarts, starting at a short delay and doubling it each time, so a crashing container does not spin the CPU. And a policy takes effect only after the container has been up for a few seconds (about ten); a container that dies immediately may behave differently while you test. For long-running Brewbase services `unless-stopped` is a good default on a single host; on orchestrators (Kubernetes) the platform restarts containers and you do not use these flags. `--restart` cannot be combined with `--rm`.

### 4.4 PID 1, signals and shutdown

**Exit codes first.** An exit code of 0 means success. A code from 1 to 125 is chosen by the program. Codes above 128 mean "killed by a signal": the code is 128 plus the signal number. So **143 = 128 + 15 (SIGTERM)** and **137 = 128 + 9 (SIGKILL)**; 139 is a crash (SIGSEGV, 128 + 11). Docker itself uses 125 (the docker command failed), 126 (command cannot be run) and 127 (command not found).

**How a stop works.** `docker stop NAME` sends **SIGTERM** (or the image's `STOPSIGNAL`; NGINX's official image uses SIGQUIT) to the container's main process, waits for a **grace period of 10 seconds** by default, and then sends **SIGKILL**. Change the wait with `docker stop -t 30 NAME` or `--stop-timeout` at run time. `docker kill NAME` skips the grace and sends SIGKILL; `docker kill -s HUP NAME` sends any other signal, for example to ask a server to reload its configuration.

**Why PID 1 is special.** In a PID namespace (C12-L02), the first process is PID 1, and the kernel treats PID 1 like an init system. The kernel does not apply the default action for a signal to PID 1: a signal such as SIGTERM that has no handler installed is **ignored** when it comes from outside the namespace. Most normal programs do not install a SIGTERM handler, because on an ordinary process the default action (terminate) is enough. So a program that works perfectly well on a laptop **ignores `docker stop` when it runs as PID 1**, and Docker waits the full ten seconds and kills it. SIGKILL cannot be ignored, which is why the kill always works.

PID 1 has a second duty: **reaping zombies**. When a process exits, its parent must collect its exit status; if the parent dies first, the orphan is adopted by PID 1, and PID 1 must collect it. An application that was never written to be an init system leaves such dead children as "zombie" entries in the process table. A few zombies are harmless; thousands can exhaust the PID limit.

**Shell form versus exec form.** In a Dockerfile (C12-L07) and with `docker run`, the command can be given in two forms:

- **Exec form**, a JSON array: `CMD ["node", "server.js"]`. Docker runs `node` directly as PID 1.
- **Shell form**, a plain string: `CMD node server.js`. Docker runs `/bin/sh -c "node server.js"`, so **the shell is PID 1** and `node` is its child. A shell as PID 1 does not forward SIGTERM to its child and, having no handler, ignores it. Result: ten seconds, then SIGKILL.

(Some shells replace themselves with the last command, but you cannot rely on it, and extra commands after the first, such as `node server.js; echo done`, always keep the shell alive.)

Exec form is necessary but **not sufficient**. Node.js as PID 1 does not terminate on SIGTERM by default either, because of the PID 1 rule. Your program has three options:

1. **Handle SIGTERM in the code:** stop accepting connections, finish in-flight work, exit. For Node.js: `process.on('SIGTERM', ...)`. This is the best option because it gives real graceful shutdown.
2. **Use an init program:** `docker run --init` (or `init: true` in Compose) starts a tiny program (`docker-init`, based on **tini**) as PID 1. It forwards signals to your process and reaps zombies. Your process is then not PID 1, so the default action for SIGTERM applies and it terminates.
3. **Both:** an init program for zombies and signals, and a handler for graceful work.

### 4.5 Looking inside a running container

| Command | What it shows |
|---|---|
| `docker logs -f --since 10m --tail 50 NAME` | The container's stdout and stderr: follow, since a time, last N lines |
| `docker exec -it NAME sh` | A new process inside the running container (not a new container) |
| `docker cp NAME:/path ./local` | Copy files out of or into a container |
| `docker inspect NAME` | The full JSON description: config, state, network, mounts |
| `docker inspect --format '{{.State.ExitCode}}' NAME` | One field, selected with a Go template |
| `docker stats --no-stream` | CPU, memory, network and block I/O per container |
| `docker top NAME` | The processes inside, as the host sees them |
| `docker events --filter event=die --since 1h` | A stream of Docker events: create, start, die, kill, stop, oom, destroy... |

`docker logs` works only for output sent to stdout and stderr, which is one more reason for the "logs to stdout" habit from C12-L01. By default Docker stores those logs in JSON files on the host with **no size limit**, so a chatty container can fill the disk. Set `--log-opt max-size=10m --log-opt max-file=3` per container, or set defaults in the daemon configuration.

`docker inspect` is the most useful diagnostic command. Its output is JSON; select with `--format` (a Go template) or pipe it to `jq`. Fields you will use constantly: `.State.Status`, `.State.ExitCode`, `.State.OOMKilled`, `.State.StartedAt`, `.State.FinishedAt`, `.RestartCount`, `.HostConfig.RestartPolicy`, `.Config.Env`, `.NetworkSettings.Ports`.

### 4.6 Cleaning up without regret

Containers, images, networks, volumes and build cache accumulate. `docker system df` shows what uses disk; `docker system df -v` shows detail. Know exactly what each prune deletes:

| Command | Deletes |
|---|---|
| `docker container prune` | All **stopped** containers |
| `docker image prune` | **Dangling** images only (untagged layers); `-a` removes all images not used by a container |
| `docker network prune` | Networks not used by any container |
| `docker volume prune` | Unused volumes; in recent releases only **anonymous** ones unless you add `--all`. **Volumes hold data**; read the prompt |
| `docker builder prune` | Build cache |
| `docker system prune` | Stopped containers, unused networks, dangling images and build cache; add `-a` for unused images and `--volumes` for volumes |

Rule of thumb: prune on your own machine freely, but on a shared or production host run `docker system df` first, never add `--volumes` without a backup, and use `--filter until=24h` to keep recent items.

## 5. Architecture and working principles

### 5.1 The path of a stop request

When you type `docker stop orders`, the CLI calls the API, dockerd asks containerd to signal the task, and the runtime sends the signal to the container's main process with an ordinary `kill` call (C12-L03 shows the layers). What happens next depends only on what PID 1 is and whether it has a handler. Four cases cover almost everything you will meet:

| Case | PID 1 is | Handler for SIGTERM? | What `docker stop` does | Typical exit code |
|---|---|---|---|---|
| A. Shell form | `/bin/sh -c "node server.js"` | No (the shell ignores it; the child never receives it) | Waits the full grace period, then SIGKILL | 137 |
| B. Exec form, no handler | `node server.js` | No | Signal ignored because of the PID 1 rule; grace period, then SIGKILL | 137 |
| C. Exec form with handler | `node server.js` | Yes | App finishes in-flight work and exits promptly | 0 (or the code the handler chooses) |
| D. Init program (`--init`) | `docker-init` (tini), with the app as its child | Not needed | tini forwards SIGTERM; the app, no longer PID 1, dies by default action; tini exits | commonly 143 |

Case C is the goal for a service. Case D is a good safety net, especially for programs that spawn child processes (they may leave zombies). Cases A and B are the cause of the "ten seconds" in the introduction. Only case C gives a *graceful* shutdown, because only there does the application get a chance to close connections and finish work. In case D the application is simply terminated by the signal's default action, which is fast but not graceful.

### 5.2 How `stop`, `kill`, `pause` and `rm` differ

- **`stop`**: polite, then forced after the grace period. Use for normal shutdown.
- **`kill`**: immediate SIGKILL by default; `-s` selects another signal. Use for a stuck container or to send reload signals.
- **`pause`**: freezes processes without a signal; the process cannot tell it was paused. Rarely needed in production.
- **`rm`**: deletes a stopped container; `rm -f` kills it first and then deletes it.

Stopping a container does not delete its writable layer or its logs; they stay until `rm`. A stopped container can be started again with `docker start`, and its processes begin again from the image's command, but anything held only in memory is gone.

### 5.3 Why logs and exit codes are your first evidence

Every question you will ask about a failing container starts from two facts: **what did the process print** (`docker logs`) and **how did it end** (exit code and `OOMKilled`). Exit code 0 means the program chose to end; 1 means an application error; 137 means SIGKILL (a forced stop, an out-of-memory kill or `docker kill`); 143 means SIGTERM; 126 and 127 mean the command could not be run or found (a wrong `CMD` or a missing file). C12-L06 builds a full diagnostic method on top of these.

## 6. Real-world engineering examples

These are illustrative scenarios.

**The slow deploy.** A Brewbase deployment script stops 20 containers one after another. Each takes ten seconds because of shell-form commands, so a rolling restart takes more than three minutes during which capacity is reduced. Switching to exec form and handling SIGTERM reduces the stop to the time the application really needs. The team measures before and after on its own hosts rather than quoting a general number.

**Orders lost on restart.** The `orders-api` accepted a `POST /orders` at the moment of a deploy. Because the process was killed at the end of the grace period, the request was cut off after the database write but before the event was published. With a SIGTERM handler that stops accepting new requests, drains the current ones and then exits, the deploy no longer loses work. (Idempotency, covered in C26, is the second line of defence.)

**Zombie processes.** A health-check script started by the application leaves defunct child processes. After days the container reaches its PID limit and stops spawning workers. Running with `--init` fixes it because tini reaps the children.

**A restart storm.** A misconfigured worker exits with code 1 at once, and `--restart always` restarts it forever, hiding the problem behind a "Restarting" status. `on-failure:5` or a health check with an alert makes the failure visible. The first action is `docker logs`, not another restart.

**The full disk.** A busy API writes 2 GB of logs per day to Docker's default JSON log file. Without `max-size` and `max-file`, the log is never rotated, and the host's disk fills. A log rotation option or a different logging driver prevents it.

## 7. Technical demonstration

All commands are for **Ubuntu 24.04 with Docker Engine** (any Linux host with Docker works). Container names start with `c12-demo-` so cleanup is easy. Output shown is typical; IDs and times vary.

### 7.1 Run modes

```bash
docker run --rm alpine echo "one-shot"
docker run -d --name c12-demo-web -p 8083:80 nginx
docker run -it --rm alpine sh -c 'echo "inside: $(hostname)"; id'
docker ps
```

```text
one-shot
<container id>
inside: <12 hex>
uid=0(root) gid=0(root) groups=0(root),...
CONTAINER ID   IMAGE   COMMAND                  CREATED   STATUS         PORTS                  NAMES
<id>           nginx   "/docker-entrypoint.…"   ...       Up 2 seconds   0.0.0.0:8083->80/tcp   c12-demo-web
```

The first container prints and is removed because of `--rm`. The second keeps running. The third is interactive; the hostname inside is the (shortened) container ID, since each container has its own UTS namespace (C12-L02), and the process runs as root inside the container by default (C12-L18 changes that).

### 7.2 Environment variables and an env file

```bash
printf 'GREETING=hello\nNODE_ENV=production\n# comment\n' > /tmp/c12-demo.env
docker run --rm -e GREETING=hi --env-file /tmp/c12-demo.env -e PATH_EXTRA alpine sh -c 'echo "$GREETING $NODE_ENV [$PATH_EXTRA]"'
```

```text
hi production []
```

Notes: the `-e GREETING=hi` option and the file both set `GREETING`; the command-line `-e` wins. `-e PATH_EXTRA` copies the variable from your shell; if it is unset there, it is not set in the container (it prints empty here). Remove the file afterwards: `rm /tmp/c12-demo.env`.

### 7.3 States and restart policies

```bash
docker create --name c12-demo-state alpine sleep 60
docker ps -a --filter name=c12-demo-state --format '{{.Names}} {{.Status}}'
docker start c12-demo-state
docker pause c12-demo-state && docker ps --filter name=c12-demo-state --format '{{.Names}} {{.Status}}'
docker unpause c12-demo-state
docker stop -t 1 c12-demo-state
docker inspect --format 'status={{.State.Status}} exit={{.State.ExitCode}}' c12-demo-state
```

```text
c12-demo-state Created
c12-demo-state Up 2 seconds (Paused)
status=exited exit=137
```

`created` to `running` to `paused` to `running` to `exited` is Figure 1 in action. `sleep 60` ignored SIGTERM (it is PID 1 without a handler), so `stop -t 1` waited one second and then sent SIGKILL: exit 137. Now a restart policy:

```bash
docker run -d --name c12-demo-crash --restart on-failure:2 alpine sh -c 'echo failing; exit 3'
sleep 4
docker inspect --format 'status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}' c12-demo-crash
docker logs c12-demo-crash
```

```text
status=exited exit=3 restarts=2
failing
failing
failing
```

The process ran three times (once, plus two restarts), then Docker gave up. If you used `--restart always` here, `docker ps` would show `Restarting (3)` indefinitely.

### 7.4 Measure a stop: PID 1 without a handler, and with `--init`

```bash
docker run -d --name c12-demo-slow alpine sleep 300
time docker stop c12-demo-slow
docker inspect --format 'exit={{.State.ExitCode}}' c12-demo-slow
docker run -d --init --name c12-demo-init alpine sleep 300
time docker stop c12-demo-init
docker inspect --format 'exit={{.State.ExitCode}}' c12-demo-init
```

The first stop takes about as long as the grace period (10 seconds by default) and exits with 137, because `sleep` as PID 1 ignores SIGTERM. The second stops in a fraction of that time, because tini forwards SIGTERM to `sleep`, which is not PID 1 and therefore dies from the default action; its exit code is typically 143. Record your own measured times; they depend on your machine.

Inspect the init process while it is running:

```bash
docker run -d --init --name c12-demo-init2 alpine sleep 300
docker top c12-demo-init2
```

```text
UID   PID     PPID    C   STIME   TTY   TIME       CMD
root  <pid>   <pid>   0   ...     ?     00:00:00   /sbin/docker-init -- sleep 300
root  <pid>   <pid>   0   ...     ?     00:00:00   sleep 300
```

### 7.5 A Node.js server in shell form and exec form

The lab provides `server.js` (a small HTTP server that logs `listening` and, unless `HANDLE_SIGTERM=0`, handles SIGTERM by closing the server and exiting 0) and two Dockerfiles:

```dockerfile
# Dockerfile.shell  (the problem: shell form, and a second command keeps the shell alive)
ARG NODE_IMAGE=node:24-alpine
FROM ${NODE_IMAGE}
WORKDIR /app
COPY server.js .
EXPOSE 3000
CMD node server.js; echo "server exited"
```

```dockerfile
# Dockerfile.exec   (the fix: exec form, the app is PID 1 and handles SIGTERM)
ARG NODE_IMAGE=node:24-alpine
FROM ${NODE_IMAGE}
WORKDIR /app
COPY server.js .
EXPOSE 3000
CMD ["node", "server.js"]
```

`ARG` before `FROM` lets you change the base image without editing the file; check Docker Hub for the current Node.js LTS tag before you rely on `24`. Build and compare:

```bash
docker build -f Dockerfile.shell -t c12-lab04:shell .
docker build -f Dockerfile.exec  -t c12-lab04:exec  .
docker run -d --name c12-demo-shell c12-lab04:shell && time docker stop c12-demo-shell
docker run -d --name c12-demo-exec  c12-lab04:exec  && time docker stop c12-demo-exec
docker logs c12-demo-exec
```

```text
{"msg":"listening","port":3000,...}
{"msg":"SIGTERM received, closing"}
```

The shell-form container waits out the grace period and ends with 137; the exec-form container logs `SIGTERM received, closing` and exits with 0 almost at once. `docker top c12-demo-shell` shows `/bin/sh -c node server.js; echo "server exited"` as PID 1 with `node` as its child, which is the whole story.

### 7.6 Inspecting a running container

```bash
docker logs --tail 5 -t c12-demo-web
docker exec -it c12-demo-web sh -c 'ls /usr/share/nginx/html && ps -o pid,comm' 2>/dev/null || true
docker cp c12-demo-web:/etc/nginx/nginx.conf /tmp/nginx.conf && head -n 3 /tmp/nginx.conf
docker inspect --format '{{.State.StartedAt}} {{.HostConfig.RestartPolicy.Name}} {{json .NetworkSettings.Ports}}' c12-demo-web
docker stats --no-stream c12-demo-web
docker top c12-demo-web
docker events --since 15m --until 0s --filter 'event=die' --filter 'container=c12-demo-slow'
```

`docker exec` starts a *new process* in the running container's namespaces (like `nsenter` in C12-L02), so it shows the container's view; the process list may show few programs because the NGINX image has no `ps` in some versions (the `|| true` hides that). `docker cp` copies a file out. `docker inspect` with a template pulls out three fields. `docker stats --no-stream` prints one line of CPU, memory (usage / limit), network and block I/O. `docker events` replays past events; here it shows the `die` event of the container you stopped, which includes its exit code in the attributes.

### 7.7 Cleanup and disk usage

```bash
docker system df
docker rm -f c12-demo-web c12-demo-state c12-demo-crash c12-demo-slow c12-demo-init c12-demo-init2 c12-demo-shell c12-demo-exec 2>/dev/null
docker container prune -f --filter "until=1m"   # stopped containers older than one minute
docker image rm c12-lab04:shell c12-lab04:exec 2>/dev/null
docker system df
```

```text
TYPE            TOTAL   ACTIVE   SIZE   RECLAIMABLE
Images          ...
Containers      ...
Local Volumes   ...
Build Cache     ...
```

`docker system df` lists four kinds of storage and how much of each is reclaimable. In the cleanup above, `rm -f` names the containers explicitly, which is safer than pruning on a machine with other work. Avoid `docker system prune -a --volumes` unless you are sure that nothing you need exists on that host.

## 8. Hands-on lab

**C12-LAB04: Graceful and ungraceful shutdowns** (tier: local-containers, free, about 45 to 60 minutes). Full instructions: `labs/LAB04_Graceful_And_Ungraceful_Shutdowns/README.md`.

Summary: build two images of a small Node.js server (shell form and exec form with a SIGTERM handler), time `docker stop` for each, add `--init` to the shell-form image and compare, then use `docker inspect` templates to extract exit codes and the restart count of a crashing container. You record your own measurements in `results.txt` and explain them in `explanation.md`. `check.sh` verifies the measured pattern (about the grace period for the shell form, short for the others), the exit codes, the restart count, and statically lints your Dockerfiles for shell-form `CMD` and `ENTRYPOINT`.

Quick start (Bash, Docker host):

```bash
cd labs/LAB04_Graceful_And_Ungraceful_Shutdowns
bash setup.sh        # copies server.js, the two Dockerfiles and tools to ~/c12-lab04; creates results.txt
# follow the README: build, measure (files/measure_stop.sh), fill results.txt, write explanation.md
bash check.sh        # PASS/FAIL lines; exits non-zero if anything fails
bash cleanup.sh      # removes c12-lab04-* containers, the c12-lab04 images and the folder
```

`solution.sh` builds, measures and writes the files for you. **Honest status:** the Dockerfile linter was run offline on both Dockerfiles and the checker's static part was tested; `server.js` was syntax-checked with Node.js. The Docker builds, the timings and the signal behaviour were **not** run by the author (no Docker host), so the expected numbers in the README are the documented behaviour (10 second default grace period), not measurements.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `docker stop` always takes about 10 seconds | PID 1 ignores SIGTERM (shell form, or no handler) | Exec form plus a SIGTERM handler, or `--init`; check with `docker top` which process is PID 1 |
| Exit code 137 on every stop | SIGKILL after the grace period | Same as above; also check for an OOM kill with `docker inspect --format '{{.State.OOMKilled}}'` |
| Exit code 127 | The command was not found in the image | Fix the `CMD` path or install the program; test with `docker run --rm -it --entrypoint sh IMAGE` |
| Exit code 126 | The file exists but is not executable, or is the wrong format | `chmod +x`; check the shebang and line endings (CRLF breaks scripts) |
| `Conflict. The container name "/x" is already in use` | A stopped container with that name exists | `docker rm x`, or use `--rm` for one-shot containers |
| `docker run` options ignored | Options were placed after the image name | Put options before the image: `docker run [options] IMAGE [command]` |
| Container shows `Restarting` forever | `--restart always` on a crashing program | Read `docker logs`; use `on-failure:N`; fix the cause |
| `docker logs` shows nothing | The app logs to a file, not to stdout/stderr | Log to stdout; or inspect with `docker exec` |
| Disk full from `/var/lib/docker/containers/*-json.log` | No log rotation | Set `--log-opt max-size` and `max-file`, or daemon defaults |
| `exec: "bash": executable file not found` | The image (often Alpine) has no bash | Use `sh` |
| `docker volume prune` deleted data | Prune removes unused volumes | Check `docker volume ls` first; keep backups; avoid `--volumes` casually |
| `docker stop` of a Compose service is slow | Same PID 1 issue | Add `init: true` or fix the entrypoint; `stop_grace_period` can adjust the wait |

**Debugging method.** For a stop that takes too long: (1) `docker top NAME` to see PID 1; (2) `docker inspect --format '{{.Config.Cmd}} {{.Config.Entrypoint}}' NAME` to see the form; (3) `docker kill -s TERM NAME` and watch whether anything happens; (4) check the exit code afterwards. For a container that will not stay up: `docker ps -a`, `docker logs`, the exit code, `docker events`.

## 10. Best practices

- **Use exec form** (`CMD ["node", "server.js"]`) for every `CMD` and `ENTRYPOINT`, so the application is PID 1 and not a shell.
- **Handle SIGTERM** in the application: stop accepting new work, finish in-flight work, close connections, exit 0.
- **Use `--init`** (or `init: true` in Compose) for programs that spawn children or that cannot handle signals.
- **Set a stop grace period** that matches the longest legitimate shutdown (`docker stop -t N`, `stop_grace_period`), and keep it short enough for rollouts.
- **Choose restart policies deliberately:** `unless-stopped` for single-host services, `on-failure:N` for jobs, none for one-shots; never rely on restarts to hide a crash.
- **Always read exit codes and logs before restarting** anything.
- **Log to stdout and limit log size** with `max-size` and `max-file`.
- **Clean up on purpose:** name containers, use `--rm` for one-shots, run `docker system df` before pruning, and never prune volumes on a host holding data without a backup.
- **Debug with `exec` and `inspect`, not by editing a running container.** Changes made inside are lost with the container.

## 11. Knowledge check

Answers are in `exercises/L04_answers.md`.

1. **(Multiple choice)** What exit code does a container show when its process was killed by SIGKILL after a stop timed out?
   a) 0  b) 1  c) 137  d) 143

2. **(Multiple choice)** Which Dockerfile line makes the Node.js process the container's PID 1?
   a) `CMD node server.js`  b) `CMD ["node", "server.js"]`  c) `CMD node server.js && echo done`  d) `RUN node server.js`

3. **(Conceptual)** Explain why a program that exits on SIGTERM on your laptop can ignore `docker stop` when it runs as PID 1 in a container.

4. **(Conceptual)** Compare `--restart on-failure:3`, `always` and `unless-stopped`. Which would you give a Brewbase worker, and which a one-off migration job?

5. **(Scenario)** `docker stop orders` takes 10 seconds and `docker inspect` shows exit code 137. List three commands you would run to find out why and what each would show.

6. **(Scenario)** After a week a container with `--restart always` has used 40 GB of disk on the host, though the application writes nothing to its own filesystem. Where did the disk go and how do you prevent it?

7. **(Practical)** Write one `docker run` command that starts `alpine sleep 300` in the background named `napper`, with `--init`, restart policy `on-failure:2`, and the environment variable `STAGE=test`. Then write the command that shows its restart policy and the command that stops it with a 3-second grace period.

8. **(Practical)** Write the `docker inspect` template that prints `exit=<code> oom=<true|false>` for a container named `worker`.

9. **(Conceptual)** What is the difference between `docker container prune`, `docker image prune`, and `docker system prune --volumes`? Which carries the most risk of data loss, and why?

## 12. Practical assignment

**Scenario.** The Brewbase `orders-api` loses in-flight orders on every redeploy. You are asked to show, with measurements, that the shutdown behaviour is a PID 1 and signal problem, and to propose the fix.

**Requirements.**

1. Complete **C12-LAB04** so that `results.txt` holds your measured stop times and exit codes for three variants: shell form, exec form with handler, and shell form with `--init`.
2. `results.txt` also holds the `RestartCount` and exit code of a crashing container started with `--restart on-failure:2`, read with `docker inspect --format`.
3. `Dockerfile.exec` passes the lint (no shell-form `CMD` or `ENTRYPOINT`); `Dockerfile.shell` is flagged by the lint and you can explain why.
4. `explanation.md` (80 to 200 words) uses the terms PID 1, SIGTERM and SIGKILL, says why the shell-form variant needed the whole grace period, and states which of the three fixes you would choose for `orders-api` and why.
5. Cleanup removes every `c12-lab04-*` container and image; `bash check.sh --cleaned` passes.

Acceptance: `bash check.sh` prints PASS for every check; your numbers are your own measurements (do not copy numbers from the lesson). Hints: `exercises/L04_hints.md`. Reference solution: `exercises/L04_solution.md`.

## 13. Lesson summary

- `docker run [options] IMAGE [command]`: `-d`, `-it`, `--rm`, `--name`, `-e`, `--env-file`, `-p`, `-w`, `--entrypoint`, `--restart`, `--init`. Options go before the image.
- Container states: created, running, paused, restarting, exited (and dead). A container lives as long as its main process; exited containers remain until `docker rm`.
- Restart policies: `no`, `on-failure[:N]`, `always`, `unless-stopped`. Restarting hides crashes unless you read logs and exit codes.
- `docker stop` sends SIGTERM (or STOPSIGNAL), waits 10 seconds by default, then SIGKILL; `docker kill` sends SIGKILL or the signal you choose. Exit code 137 is 128 + 9, 143 is 128 + 15.
- PID 1 ignores signals it has no handler for, and must reap zombies. Shell-form commands make a shell PID 1 and break shutdown. Fix with exec form plus a SIGTERM handler, and/or `--init` (tini).
- Inspect with `logs`, `exec`, `cp`, `inspect --format`, `stats`, `top` and `events`.
- Clean up deliberately: know what each prune deletes, and treat volumes as data.

**Next:** C12-L05 opens the image itself: layers, tags and digests, and how to pick a base image you can trust.

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the CLI reference for `docker run`, `docker stop` and the prune commands. https://docs.docker.com/
- **Docker: Get started guides and workshop** (Docker Inc.): the official hands-on path from a first container to a multi-service application. https://docs.docker.com/get-started/
- **Docker: Building best practices** (Docker Inc.): includes guidance on `CMD`, `ENTRYPOINT` and exec form. https://docs.docker.com/build/building/best-practices/
- **DevOps Directive Docker Course** (Sid Palas): a free project-based course with a video and a repository. https://github.com/sidpalas/devops-directive-docker-course
