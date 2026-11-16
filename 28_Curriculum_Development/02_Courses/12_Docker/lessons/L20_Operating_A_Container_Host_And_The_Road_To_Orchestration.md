---
id: C12-L20
course: C12
module: C12-M7
title: Operating a container host and the road to orchestration
level: intermediate
type: mixed
estimated_minutes: 120
prerequisites: [C12-L19, C12-L15]
environment: local-vm
cost: "Free. One disposable Ubuntu 24.04 virtual machine with Docker Engine; public images only."
tools: ["Ubuntu 24.04 VM with Docker Engine (root access)", "Docker Compose v2", "jq, curl", "A second, disposable dockerd instance created by the lab (no change to the main daemon)"]
diagrams: [C12-D16]
labs: [C12-LAB20]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Operating a container host and the road to orchestration

## 1. Lesson introduction

On a Friday afternoon the Brewbase deploy pipeline fails with `no space left on device`. Nothing about the release is wrong. The server's disk is full, and when someone finally runs `du`, a single file accounts for most of it: the log of the `worker` container, which has been printing one debug line per order event since a developer switched on verbose logging three weeks ago. Docker's default logging driver keeps those logs on the host with **no size limit**. The database container on the same host can no longer write, and the team spends the evening deciding which of the files they are afraid to delete is safe to delete.

This lesson is about the unglamorous half of running containers: the **host**. You have learned to build, run, network, store, ship and secure containers. Now you learn what keeps the machine under them healthy: where the disk goes, how to rotate logs, what the daemon's configuration file controls, how restart policies behave at boot, how to watch the host, and how to roll out a new version without a gap by hand. At the end you will use that experience to answer a question every team eventually faces: **is one host running Compose enough, or do we need an orchestrator?**

**The problem this lesson solves:** a container platform that works on day one stops working on day ninety because of slow, predictable resource leaks (logs, images, build cache) and unplanned restarts. Operating the host means setting limits and routines before the leak, and deciding with criteria, not fashion, when a single host stops being enough.

## 2. Prerequisites

- [C12-L19](L19_Podman_Rootless_Containers_And_Quadlet.md): systemd services, restart behaviour at boot and rootless limits.
- C12-L15: troubleshooting a multi-container stack with logs, `inspect` and events. This lesson reuses those tools on the host itself.
- C02-L17 (the course's owner link): disk usage and filesystems on Linux: `df`, `du`, inodes and mounts.

**Self-check:**

1. What does `df -h` show, and how does it differ from `du -sh`? (`df` reports the free and used space of whole filesystems; `du` adds up the size of the files under a path.)
2. What is an inode? (A filesystem record describing a file; a filesystem can run out of inodes even with free space.)
3. What does a Docker restart policy do? (It tells the daemon whether to start a container again after it exits or after the daemon starts.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure log rotation, live-restore and default settings for a Docker host in `daemon.json`.
2. Diagnose and recover a host whose disk is full of logs, images and build cache.
3. Evaluate when a single-host Compose deployment is sufficient and when an orchestrator is required, using availability, scaling and rollout criteria.

## 4. Conceptual explanation

### 4.1 Where a container host keeps things

Everything Docker stores lives under one directory, the **data root**, `/var/lib/docker` by default (the `data-root` setting changes it). Four kinds of content grow there:

| Content | What it is | Grows when |
|---|---|---|
| **Images** | Read-only layers of every image pulled or built, stored by the storage driver (`overlay2`) | You pull new versions and never remove old ones; builds leave **dangling** images (untagged, a tag moved off them) |
| **Containers' writable layers** | What a container wrote to its own filesystem | An application writes inside the container instead of to a volume |
| **Volumes** | Named and anonymous volumes (`/var/lib/docker/volumes`) | Databases and uploads grow; abandoned anonymous volumes accumulate |
| **Build cache** | Intermediate results of builds kept by BuildKit | Every build; it is bounded only if you bound it |
| **Container logs** | One log file per container under `containers/<id>/` by default | The application prints; **never rotated unless you configure it** |

Two commands show the totals:

```bash
docker system df
docker system df -v
```

`docker system df` prints one row each for **Images**, **Containers**, **Local Volumes** and **Build Cache**, with a total, an active count and a **RECLAIMABLE** size, which is the part that is not used by any container and could be removed. `-v` lists every image, container, volume and cache record with its size, which tells you which one is responsible. The command does **not** include container logs; for those, look at the files themselves (`docker inspect --format '{{.LogPath}}' NAME` prints the path) or at the filesystem with `du -xh --max-depth=1 /var/lib/docker`.

### 4.2 Logging drivers and rotation

A container's **logging driver** decides what happens to its standard output and error. The principle from the first lesson is that applications write logs to stdout and stderr and let the platform collect them. The driver is how.

| Driver | Where logs go | Rotation by default | `docker logs` works |
|---|---|---|---|
| **`json-file`** (default) | A JSON file per container on the host | **No: unlimited growth** | Yes |
| **`local`** | A compact binary file per container on the host | Yes (default 20 MB per file, 5 files) | Yes |
| **`journald`** | The systemd journal | Governed by journald's own limits | Yes |
| `syslog`, `fluentd`, `gelf` and others | A remote collector | Depends on the receiver | Yes in current Engines, through a local cache |

The simplest fix for the Friday story is to bound the default driver, with two options: `max-size` (the size at which Docker rolls the file) and `max-file` (how many rolled files to keep). Per container:

```bash
docker run -d --name worker --log-driver json-file --log-opt max-size=10m --log-opt max-file=3 brewbase/worker:1.4.0
```

In Compose:

```yaml
services:
  worker:
    image: brewbase/worker:1.4.0
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"
```

The worst-case disk use of that container's logs is `max-size x max-file`, here 30 MB. Better still is to set it **once for the host** in `daemon.json` (4.3), so that no container is forgotten. Two cautions. First, a daemon default applies only to containers **created after** the change; existing containers keep the logging settings they were created with, so the chatty worker must be **recreated**. Second, rotation limits disk use but not the **rate** of logging: a service that prints thousands of lines per second still loses old lines quickly and burns CPU. Fix the logging level too. If logs matter for audits, send them to a collector (journald or a remote driver) instead of relying on files on the host.

By default, delivery of logs from the application to the driver blocks if the driver is slow. The option `mode: non-blocking` (with `max-buffer-size`) trades that for the risk of **dropping** log lines when the buffer fills; choose it consciously, for services where being responsive matters more than a complete log.

### 4.3 daemon.json: the host's settings file

The Docker daemon reads `/etc/docker/daemon.json` at start. It is a JSON file (no comments, and a trailing comma makes the daemon refuse to start), and its keys mirror the daemon's command-line flags. The ones that matter for operations:

```json
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" },
  "live-restore": true,
  "default-address-pools": [ { "base": "10.200.0.0/16", "size": 24 } ],
  "registry-mirrors": ["https://mirror.lab.test:5000"],
  "default-ulimits": { "nofile": { "Name": "nofile", "Soft": 65536, "Hard": 65536 } },
  "builder": { "gc": { "enabled": true, "defaultKeepStorage": "20GB" } }
}
```

What each does:

- **`log-driver` and `log-opts`**: the default logging for **new** containers (4.2).
- **`live-restore`**: when `true`, running containers keep running while the daemon is stopped or restarted, for example during an engine upgrade. Without it, stopping the daemon stops every container. It does not work together with Swarm mode, and some daemon option changes still require recreating containers; read the documentation for the limits before relying on it.
- **`default-address-pools`**: the IP ranges from which Docker allocates subnets for user-defined networks. The defaults can overlap a corporate VPN or an on-premises range, which produces mysterious "network unreachable" faults; choose a range you know is free.
- **`registry-mirrors`**: the pull-through cache for Docker Hub images from L16.
- **`default-ulimits`**: default process limits (for example open files) for containers. Docker has **no daemon-wide default for memory or CPU limits**: those are per container (`--memory`, Compose `mem_limit`), so host-level defaults are enforced by process (templates and reviews) and, in an orchestrator, by policy.
- **`builder.gc`**: garbage collection for the BuildKit cache, bounded by `defaultKeepStorage`, so that the cache cannot grow without limit.
- **`data-root`**: move the storage to a bigger disk. Mount it **before** the daemon starts, and keep it separate from `/` so that a full Docker disk does not stop the whole operating system.

**Validate before restarting:** `sudo dockerd --validate --config-file=/etc/docker/daemon.json` checks the file and reports errors without starting anything. **Reload or restart?** Only some options can be applied with a reload (`sudo kill -SIGHUP $(pidof dockerd)`, or `systemctl reload docker`): among them `debug`, `live-restore`, `registry-mirrors`, `insecure-registries`, `labels` and the concurrent download limits. Logging defaults, `data-root`, address pools and `default-ulimits` need a **restart**. Finally, the same setting must not be given twice: if the systemd unit starts `dockerd` with `-H` and `daemon.json` also has `hosts`, the daemon refuses to start with a message saying the directive was specified both as a flag and in the file.

### 4.4 Disk hygiene: finding, freeing and not losing data

When a host fills up, the order of operations matters, because the wrong cleanup command deletes a database.

**Find first.** `df -h /var/lib/docker` (or the mount that holds it) and `df -i` (inodes) tell you whether it is space or inodes. `docker system df -v` names the big images, volumes and cache entries. `sudo du -xh --max-depth=2 /var/lib/docker | sort -h | tail` finds big directories, and for logs `sudo ls -lhS /var/lib/docker/containers/*/*-json.log | head` lists the largest log files.

**Free the safe things first, from safest to riskiest:**

| Command | What it removes | Risk |
|---|---|---|
| `docker image prune` | **Dangling** images (untagged layers left when a tag moved) | Low |
| `docker builder prune` (with `--filter until=168h` or `--keep-storage 5GB`) | Unused build cache | Low: the next build is slower |
| `docker container prune` | **Stopped** containers | Low to medium: removes their writable layer and logs, and anything you meant to inspect |
| `truncate -s 0 $(docker inspect --format '{{.LogPath}}' NAME)` | The contents of one container's log file, without stopping it | Low: the old log lines are gone; the container keeps writing |
| `docker image prune -a` | **All** images not used by a container | Medium: next start of a stopped service pulls again (and may hit pull limits) |
| `docker volume prune` | Unused **anonymous** volumes (since Engine 23); with `-a` all unused volumes | **High**: a database volume of a stopped container counts as "unused" |
| `docker system prune --volumes` | Several of the above including volumes | **High**: never run it on a host you have not inspected |

Two habits make this safe. **List before you delete** (`docker volume ls`, `docker system df -v`) and never prune volumes on a host where a stopped database container might need its data. **Prune on a schedule with filters** (for example, `docker image prune -a --filter until=720h` weekly) so the emergency version never happens. Pair that with **alerts** at 70 or 80 percent disk use so someone acts before a deploy fails.

A full disk causes more than failed deploys: containers fail to write, databases can corrupt or refuse writes, and the Docker daemon may fail to start because it cannot write its own state. Free a little space first, then make the real fix. After recovery, **write down the prevention** (rotation, build-cache limit, schedule, alert), or it will happen again.

### 4.5 Restart policies, boot order and systemd

A **restart policy** tells the daemon what to do when a container exits or the daemon starts:

| Policy | Behaviour |
|---|---|
| `no` (default) | Never restart |
| `on-failure[:N]` | Restart only if the exit code is non-zero, at most N times |
| `always` | Restart whenever it stops, and start it when the daemon starts (a container you stopped manually restarts when the daemon restarts) |
| `unless-stopped` | Like `always`, but a container you stopped manually stays stopped after a daemon restart |

In Compose the key is `restart:`. Docker waits between restarts, doubling a short delay up to a cap, so that a crash loop does not consume the host; `docker inspect --format '{{.RestartCount}}' NAME` shows how many restarts happened, and a count that keeps rising means the service is crash-looping, which is a bug to fix, not a feature working.

For the **boot sequence**, remember what is ordered and what is not. systemd starts `docker.service` (make sure it is enabled: `systemctl enable docker`). The daemon then starts containers that have a restart policy, **in no guaranteed order**. `depends_on` with health conditions orders services inside one Compose project at `docker compose up`, but it does **not** apply when the daemon restarts containers on its own. So services must **tolerate dependencies not being ready**: the application retries its database connection with a backoff, rather than exiting. If you want the whole stack brought up by Compose at boot (with its ordering), manage it as a systemd service: a oneshot unit with `After=docker.service network-online.target`, `ExecStart=/usr/bin/docker compose -f /opt/brewbase/compose.yaml up -d --wait` and `RemainAfterExit=yes`. Other host services that need containers should declare `After=docker.service` and `Requires=docker.service`.

### 4.6 Watching a container host

Four built-in tools cover first-line monitoring:

- **`docker stats`** shows per-container CPU percent, memory use against its limit, network and block I/O and PIDs, refreshed live; `docker stats --no-stream` prints once, and `--format` shapes the output for scripts.
- **`docker events`** streams daemon events (container start, die, oom, health_status), with `--since` and `--filter`, to see what happened around an incident.
- **`docker top NAME`**, **`docker inspect`** and **`docker logs --since 10m NAME`** for one container.
- **`journalctl -u docker`** for the daemon's own messages (failed starts, storage errors).

For history and alerting you need a metrics system. The common pattern is a small collector such as **cAdvisor** (it reads the host's cgroups and exposes per-container CPU, memory, network and filesystem metrics at an HTTP `/metrics` endpoint) scraped by Prometheus and charted in Grafana; observability, with all its depth, is C25. At minimum, alert on: **disk use of the data root**, **container restarts and OOM kills**, **daemon down**, **memory pressure on the host** and **failed health checks**. Every incident in this lesson would have been caught by the first one.

### 4.7 Zero-downtime deploys on one host, by hand

`docker compose up -d` after changing an image **recreates** the changed service: it stops the old container and starts the new one. For a few seconds, or longer if the application starts slowly, nothing answers. Compose is a convenient single-host tool, not a rollout engine. You can reduce the gap with a **health-gated replacement** that you do by hand (or in a script) behind a reverse proxy:

1. Run a reverse proxy container (nginx, Traefik, Caddy) that owns the published ports and forwards to the service by name on a Docker network.
2. Start the **new** version next to the old one under a different name (`orders-api-v2`), on the same network. Do not publish its port.
3. Wait until its health check reports healthy: `until [ "$(docker inspect -f '{{.State.Health.Status}}' orders-api-v2)" = healthy ]; do sleep 1; done`.
4. Tell the proxy to send traffic to the new one (change the upstream and reload the proxy configuration).
5. Watch error rates for a few minutes, then stop and remove the old container. To roll back, change the upstream again.

This works, and it shows exactly what an orchestrator automates. Its **limits** matter: it is manual or scripted by you; it runs on **one host**, which remains a single point of failure; your proxy is a new component to operate; **database changes must be compatible with both versions** at once (add columns first, remove old ones in a later release); and a mistake in your script has no safety net. Scaling to more replicas on one host uses `docker compose up --scale orders-api=3` with a proxy balancing across them, but only one host's CPU and memory.

### 4.8 What orchestration adds, and when you need it

An **orchestrator** is a control system that you give a **desired state** ("three replicas of `orders-api:1.4.0`, each with 256 MiB of memory, behind one name") and that continuously works to make reality match it, across **many hosts**. What it adds to one host running Compose:

- **Scheduling:** choosing which host runs each container based on free resources, constraints and spreading rules.
- **Self-healing across hosts:** if a host dies, the containers are started elsewhere; a failing container is restarted or replaced according to its health checks.
- **Service discovery and load balancing** across hosts, with stable names for groups of replicas.
- **Rollouts and rollbacks** with readiness gating, surge and unavailability limits, history and automatic undo.
- **Configuration and secret distribution,** resource quotas, network policy, autoscaling and a common API for many teams.

None of that is free. An orchestrator has its own operations burden, vocabulary and failure modes. The honest decision uses criteria:

| Question | A "yes" points to | Compose on one host is fine when |
|---|---|---|
| Must the service survive the loss of a whole host without people acting? | Orchestrator (or at least two hosts and a load balancer) | A repair window of tens of minutes is acceptable |
| Must deploys cause no user-visible gap? | Rolling updates in an orchestrator (or hand-made replacement for one service) | A few seconds or a maintenance window is acceptable |
| Does the workload exceed one host, or need to grow and shrink with demand? | Orchestrator | It fits one host with headroom |
| Do many teams deploy many services and need policy and self-service? | Orchestrator or a platform built on one | One small team deploys a handful of services |
| Does the team have the skill and time to run the platform? | Consider a **managed** orchestrator or container service from a cloud provider | The team's time is better spent on the product |

For Brewbase's seven services at a single café chain's scale, one operated host can be a perfectly reasonable answer. The criteria change when the business adds a second region, a service-level objective that a host failure would break, or ten more teams.

**Docker Swarm** is the orchestrator built into the Docker Engine ("swarm mode", `docker swarm init`, `docker service`, `docker stack`). It is simpler than Kubernetes and still works, but it is a **niche option** today: it receives little new development, its ecosystem and job market are small compared with Kubernetes, and the tools you would want (ingress controllers, operators, GitOps, policy engines) are built for Kubernetes. Verify its current status on the Docker documentation before you rely on it. That is why this course moves to Kubernetes in C15, which assumes everything you learned here: images, registries, health checks, configuration, volumes, resource limits and security settings all carry over.

## 5. Architecture and working principles

### 5.1 One host to a cluster as a decision flow

The diagram turns section 4.8 into a sequence of questions. Start at the top with what you have, and the answers decide whether you stay or move.

```mermaid
%% C12-D16 From one container host to an orchestrated cluster
%% Used in: C12-L20. Alt text: A decision flow that starts at a single Docker host running Compose and asks four questions in turn: whether a host failure can be tolerated, whether the deploy gap can be tolerated, whether capacity exceeds one host, and whether many teams need self-service. If all answers allow it the flow stays on one operated host; any failure leads to an orchestrator such as Kubernetes, with a middle stop at a managed container service.
flowchart TB
    A["One host running a Compose stack<br/>(this course so far)"] --> O["Operate it well first:<br/>log rotation, live-restore, restart policies,<br/>monitoring, backups, pruning routine"]
    O --> Q1{"Can the service be down<br/>while one host is repaired?"}
    Q1 -- "yes" --> Q2{"Is a short gap during<br/>each deploy acceptable?"}
    Q1 -- "no: need survival of a host loss" --> ORCH
    Q2 -- "yes" --> Q3{"Does the workload fit<br/>on one host with headroom?"}
    Q2 -- "no: need zero-downtime rollouts" --> HAND["Hand-made health-gated replacement<br/>behind a reverse proxy (limits: one host,<br/>manual steps, your own scripts)"]
    HAND --> Q4
    Q3 -- "yes" --> Q4{"Do many teams need<br/>self-service deploys and policy?"}
    Q3 -- "no: need many hosts" --> ORCH
    Q4 -- "no" --> STAY["Stay on one operated host<br/>(a sufficient and honest answer)"]
    Q4 -- "yes" --> ORCH["Orchestrator: scheduling, self-healing across hosts,<br/>service discovery, rolling updates<br/>(Kubernetes, C15; or a managed container service)"]
    classDef good fill:#dcfce7,stroke:#166534,color:#1c1917
    classDef move fill:#fef9c3,stroke:#854d0e,color:#1c1917
    class STAY good
    class ORCH,HAND move
```

*Figure C12-D16. From one operated container host to an orchestrator: four questions, and the point at which a hand-made rollout or a cluster becomes the sensible answer.*

1. You always begin by operating the single host properly (rotation, live-restore, restart policies, monitoring, pruning). Many problems blamed on "needing Kubernetes" are really a missing log limit.
2. The first question is about **availability**: if the host fails, can the service wait for a repair? If not, a single host is not enough, whatever else is true.
3. The second is about **rollouts**: if a gap during each deploy is not acceptable, you need health-gated replacement, either by hand on one host (with its limits) or from an orchestrator.
4. The third is about **capacity**: if the workload does not fit one host, you need scheduling across hosts.
5. The fourth is about **organisation**: many teams and policies need a platform; otherwise you can stay.
6. The yellow boxes are the points of change; the green box is a legitimate end of the road. Moving is justified by a **named criterion**, not by habit.

**Alt text:** a decision flow from a single Compose host through four questions about host failure, deploy gaps, capacity and teams, ending in either staying on one operated host or an orchestrator.

### 5.2 A host operations checklist

| Area | Setting or routine | Evidence |
|---|---|---|
| Logs | Default `log-opts` with `max-size` and `max-file`; applications log at a sensible level | `docker info --format '{{.LoggingDriver}}'`, `daemon.json`, `docker inspect` of a **new** container |
| Daemon | `live-restore: true`; address pools that avoid corporate ranges; validated `daemon.json` | `docker info --format '{{.LiveRestoreEnabled}}'` |
| Disk | Data root on its own filesystem; build-cache limit; scheduled prune with filters; alert at 70 to 80 percent | `df -h`, `docker system df`, the monitoring alert |
| Restart | Every long-running service has a restart policy; applications retry dependencies | `docker inspect -f '{{.HostConfig.RestartPolicy.Name}}'` |
| Boot | `docker.service` enabled; stack managed by a systemd unit if ordering matters | `systemctl is-enabled docker`, a reboot test |
| Monitoring | Disk, restarts, OOM kills, daemon health, memory pressure | Alerts exist and have fired in a drill |
| Recovery | Volume backups tested (L12), prune never touches volumes without a check | A restore drill |
| Rollout | Health-gated replacement procedure written down and tried | A runbook and a rollback rehearsal |

## 6. Real-world engineering examples

**Example 1: the unrotated log.** The Friday story. Recovery was to truncate the log of the one container, remove dangling images and the old build cache, and then set `log-opts` in `daemon.json`, restart the daemon and **recreate** the worker so that it picked up the new defaults. The prevention list: rotation as a host default, a disk alert at 80 percent, the debug logging level moved out of production configuration, and a weekly filtered prune. The expensive lesson was that the daemon setting had not helped the worker until it was recreated.

**Example 2: the prune that ate the database.** An engineer, short of space, runs `docker system prune -a --volumes`. The PostgreSQL container happened to be stopped for maintenance, so its named volume counted as unused and was deleted with the rest. A backup from the previous night saved the day; the team then banned `--volumes` in runbooks, added a "list first" step and moved the databases to a separate filesystem with its own backup. Lesson: "unused" means "not attached to a running container", not "not needed".

**Example 3: the reboot that started things in the wrong order.** After a kernel patch the host reboots. The API container starts before the database is ready, fails its first connection and, because it exits on error with `restart: unless-stopped`, restarts in a loop until the database is up; one dependent service, with no retry logic, never recovers. The fix is in the application (retry with backoff), not in the host. The team keeps `depends_on` for development and starts the production stack from a systemd unit that runs `docker compose up -d --wait`.

**Example 4: choosing to stay.** Brewbase's single-café-chain deployment runs seven services on one well-operated host with nightly volume backups, a spare host built from the same script, and deploys at 03:00 with a 30-second gap. The criteria table gives "stay" on every row. Eighteen months later the business signs a contract with an availability objective that a host failure would break, and the row changes to "orchestrator". The team can say, with evidence, why they stayed and why they moved.

*These are illustrative scenarios, not reports about named organisations.*

## 7. Technical demonstration

The commands run on a **disposable Ubuntu 24.04 VM with Docker Engine**, as a user who can run `docker` and `sudo`. Outputs show the shape; sizes and IDs will differ. The lab uses a **second, isolated daemon** so that you never fill the real one.

### 7.1 Where is the disk going?

```bash
df -h /var/lib/docker
docker system df
```

```text
Filesystem      Size  Used Avail Use% Mounted on
/dev/<disk>     <n>G  <n>G  <n>G  <n>% /
TYPE            TOTAL   ACTIVE   SIZE    RECLAIMABLE
Images          <n>     <n>      <size>  <size> (<n>%)
Containers      <n>     <n>      <size>  <size> (<n>%)
Local Volumes   <n>     <n>      <size>  <size> (<n>%)
Build Cache     <n>     <n>      <size>  <size>
```

`df` is about the whole filesystem; `docker system df` splits Docker's own use into four rows. Add `-v` to list individual items.

### 7.2 A chatty container, with and without rotation

```bash
docker run -d --name chatty --log-opt max-size=100k --log-opt max-file=3 docker.io/library/busybox:1.36 \
  sh -c 'while true; do echo "order-event $(date) padding padding padding padding padding"; sleep 0.01; done'
sleep 20
LOG="$(docker inspect --format '{{.LogPath}}' chatty)"
sudo ls -l "$(dirname "$LOG")" | grep json
docker rm -f chatty
```

```text
-rw-r----- 1 root root  <about 100 KB> ... <id>-json.log
-rw-r----- 1 root root  <about 100 KB> ... <id>-json.log.1
-rw-r----- 1 root root  <about 100 KB> ... <id>-json.log.2
```

With `max-size=100k` and `max-file=3`, Docker keeps at most three files of about 100 KB each; older lines are discarded. Repeat the run **without** the two `--log-opt` flags and `ls` shows a single file that keeps growing. (Remove that container too; do not leave it running.) Note that the log path is root-readable only: a normal user reads logs through `docker logs`.

### 7.3 Validate a daemon.json, then check what the daemon is using

```bash
sudo cp /etc/docker/daemon.json /etc/docker/daemon.json.bak 2>/dev/null || true
cat <<'JSON' | sudo tee /tmp/daemon-candidate.json
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" },
  "live-restore": true
}
JSON
sudo dockerd --validate --config-file=/tmp/daemon-candidate.json
docker info --format 'logging={{.LoggingDriver}} live-restore={{.LiveRestoreEnabled}}'
```

```text
configuration OK
logging=json-file live-restore=false
```

`--validate` checks the file without starting the daemon. `docker info` shows what the **running** daemon uses, which differs from the file until the daemon is restarted. To apply it on a lab VM: copy the candidate to `/etc/docker/daemon.json`, run `sudo systemctl restart docker`, check `docker info` again (`live-restore=true`), then start a **new** container and confirm that `docker inspect --format '{{.HostConfig.LogConfig}}' NAME` shows the options. A container created **before** the change still shows the old, empty options. On a machine you care about, do this in a maintenance window.

### 7.4 What live-restore buys you

```bash
docker run -d --name keeps-running docker.io/library/busybox:1.36 sleep 3600
sudo systemctl restart docker
docker ps --format '{{.Names}} {{.Status}}'
docker rm -f keeps-running
```

```text
keeps-running Up 8 seconds
```

With `live-restore: true`, the container survives the daemon restart and keeps its uptime (here "Up 8 seconds" counts from before the restart; without live-restore the container would have been stopped, and with `restart: always` it would show a fresh start). If you see a fresh uptime, `live-restore` is not on in the running daemon.

### 7.5 A health-gated replacement by hand

```bash
docker network create demo
HC='--health-cmd "wget -q -O /dev/null http://127.0.0.1/" --health-interval 2s --health-retries 3'
start() {  # start NAME VERSION
  eval docker run -d --name "$1" --network demo $HC --entrypoint sh docker.io/library/nginx:1.27-alpine \
    -c "'echo $2 > /usr/share/nginx/html/index.html; exec nginx -g \"daemon off;\"'" >/dev/null
}
start api-v1 v1
cat > /tmp/proxy.conf <<'CONF'
upstream api { server api-v1:80; }
server { listen 80; location / { proxy_pass http://api; } }
CONF
docker run -d --name proxy --network demo -p 127.0.0.1:8088:80 -v /tmp/proxy.conf:/etc/nginx/conf.d/default.conf:ro docker.io/library/nginx:1.27-alpine >/dev/null
sleep 3; curl -s http://127.0.0.1:8088/
```

```text
v1
```

Now the replacement:

```bash
start api-v2 v2
until [ "$(docker inspect -f '{{.State.Health.Status}}' api-v2)" = healthy ]; do sleep 1; done
sed -i 's/api-v1/api-v2/' /tmp/proxy.conf && docker exec proxy nginx -s reload
for i in 1 2 3; do curl -s http://127.0.0.1:8088/; done
docker rm -f api-v1
```

```text
v2
v2
v2
```

The new container ran next to the old one, was proven healthy **before** it got traffic, and the proxy was switched by a reload, so requests never saw a gap. To roll back, switch the upstream again. Clean up with `docker rm -f proxy api-v2; docker network rm demo; rm /tmp/proxy.conf`. This is the pattern an orchestrator automates for many services, on many hosts, with undo and history.

**Common errors.** `dockerd --validate` reports `invalid character` for a trailing comma or a comment in `daemon.json`. After `systemctl restart docker` the daemon fails to start with `the following directives are specified both as a flag and in the configuration file: hosts`: remove `hosts` from the file or override the unit's `ExecStart`. `docker system prune` reports `Total reclaimed space: 0B` when everything is in use: look at `docker system df -v` instead. A `nginx: [emerg] host not found in upstream "api-v2"` on reload means the new container is not running or not on the same network.

## 8. Hands-on lab

**C12-LAB20: Break the machine: the container host is out of disk** (tier: local-vm, free, about 75 to 100 minutes). Full instructions: `labs/LAB20_Break_The_Machine_The_Container_Host_Is_Out_Of_Disk/README.md`.

Summary: on a **disposable Ubuntu 24.04 VM**, `setup.sh` (as root) creates a 1 GiB loop-mounted filesystem and starts a **second, isolated Docker daemon** on it (its own socket, `/run/c12lab20/docker.sock`), so your real Docker is never touched. In it run a `pgdata` volume holding an order marker, dangling images, build cache and a chatty `worker` whose unrotated log fills the disk. New deployments fail with `no space left on device`. You find the causes, recover **without losing the volume**, set log rotation and `live-restore` in the lab daemon's `daemon.json`, recreate the worker, and write `PREVENTION.md`. `check.sh` verifies free space above 30 percent, rotation options in the config **and** on the recreated worker, live-restore, the data marker, a working run, and the prevention note.

Quick start (on the VM, as root):

```bash
cd labs/LAB20_Break_The_Machine_The_Container_Host_Is_Out_Of_Disk
sudo bash setup.sh                 # creates the loop disk and the lab daemon; takes a few minutes
export DOCKER_HOST=unix:///run/c12lab20/docker.sock
docker run --rm --network none docker.io/library/busybox:1.36 true   # fails: no space left on device
sudo bash check.sh                 # fails until recovered
```

`sudo bash solution.sh` applies the reference recovery; `sudo bash cleanup.sh` stops the lab daemon and removes the loop disk. **Status:** the scripts are syntax-checked only; the second-daemon technique, fill rates and error messages have not been run on a VM, so treat this as `partial` until a run is recorded.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `no space left on device` on pull, build or run | Data-root filesystem full (space or inodes) | `df -h`, `df -i`, `docker system df -v`; free the safe things first |
| `docker system df` looks small but the disk is full | Container logs are not in that report | `ls -lhS /var/lib/docker/containers/*/*-json.log`, or check other filesystem users |
| New `log-opts` have no effect | The container was created before the change | Recreate the container |
| Daemon will not start after editing `daemon.json` | Invalid JSON, or a key given both as flag and in the file | `dockerd --validate`; `journalctl -u docker -e` |
| `docker system prune --volumes` deleted a database | "Unused" includes volumes of stopped containers | Restore from backup; ban `--volumes` in runbooks; list before pruning |
| Containers died when the daemon was restarted | `live-restore` is off | Enable it, restart once, and test with a throwaway container |
| Crash-looping container fills logs and CPU | Restart policy plus a failing start | Fix the cause; limit with `on-failure:N`; read `RestartCount` |
| Services fail after reboot but work after manual `up` | Boot ordering: dependencies not ready | Application retries; start the stack from a systemd unit with `up -d --wait` |
| Two networks clash with the VPN range | Default address pool overlaps | Set `default-address-pools`, recreate the networks |
| Deploy causes a visible outage | Compose recreates the service | Health-gated replacement behind a proxy, or an orchestrator |

**Debugging method for a full disk:** (1) free a **little** safe space so you can work (dangling images, one log), (2) find the big items with `df`, `du` and `docker system df -v`, (3) free the rest from safest to riskiest, **checking volumes before pruning**, (4) fix the cause (rotation, limits, the chatty application), (5) record the prevention and add an alert.

**Debugging the lab check.** `FAIL free space above 30 percent` means the loop filesystem is still more than 70 percent used: look for the biggest remaining item with `docker system df -v` and the log files under `/mnt/c12lab20/docker/containers`. `FAIL daemon.json sets max-size and max-file` means `/etc/c12lab20/daemon.json` lacks `log-opts`. `FAIL worker uses the rotation options` means the worker was not recreated after the daemon restart. `FAIL data volume marker intact` means the volume was deleted or modified: the lab cannot repair that, so run `cleanup.sh` and start again. `FAIL a new container can run` means the disk is still full or the daemon is down.

## 10. Best practices

- **Set log rotation as a host default** (`log-opts` with `max-size` and `max-file`) and per service in Compose where needed; recreate containers after changing it.
- **Enable `live-restore`** so daemon restarts and engine upgrades do not stop workloads, and test it.
- **Keep the data root on its own filesystem** and size it with headroom; alert at 70 to 80 percent.
- **Bound the build cache** (`builder.gc`) and run a **scheduled, filtered prune**; never run `--volumes` without checking.
- **Separate and back up database volumes,** and rehearse the restore (L12).
- **Give every long-running service a restart policy** and make applications **retry** their dependencies.
- **Manage the stack from systemd** when boot ordering matters, and prove it by rebooting.
- **Watch the host:** disk, restarts, OOM kills, memory pressure, daemon health; build history in a metrics system (C25).
- **Validate configuration** (`dockerd --validate`) before restarting the daemon, and keep a backup of the previous file.
- **Decide on an orchestrator with named criteria** (availability, scale, rollout, teams, skills), not by habit; write the decision down.
- **Write the prevention** after every incident, and turn it into an alert or a routine.

## 11. Knowledge check

Answers are in `exercises/L20_answers.md`.

1. **(Multiple choice)** Docker's default logging driver, `json-file`, with no options: what is the log size limit? a) 10 MB  b) 100 MB per file, 5 files  c) There is no limit  d) Controlled by the container's memory limit

2. **(Multiple choice)** You add `log-opts` to `/etc/docker/daemon.json` and restart the daemon. What happens to a container that was created before the change? a) It uses the new options at once  b) It keeps its old logging settings until it is recreated  c) It is removed  d) It switches to the `local` driver

3. **(Conceptual)** What does `live-restore` do, and name two limits or cautions of relying on it.

4. **(Scenario)** A host is at 98 percent disk. `docker system df` shows Images 6 GB, Containers 0.4 GB, Local Volumes 3 GB and Build Cache 4 GB, but the filesystem holds 60 GB. Where do you look next, and why?

5. **(Scenario)** A colleague proposes `docker system prune -a --volumes` to "clean up quickly". Explain what could be lost, and give a safer sequence that frees space in order of risk.

6. **(Scenario)** After a host reboot, the API container restarts three times before it stays up, and the worker never recovers. What is the likely cause, what does `depends_on` have to do with it, and what are two fixes?

7. **(Conceptual)** Describe the health-gated replacement procedure on one host in five steps, and name three limits compared with an orchestrator's rolling update.

8. **(Calculation)** A service logs about 2 MB per hour with the default `json-file` driver and no options. How much space does it use after 30 days? With `max-size=10m` and `max-file=3`, what is the worst-case log size, and what does that mean for how far back you can read?

9. **(Practical)** Write the `daemon.json` that sets log rotation (10 MB, 3 files), enables `live-restore` and limits the build cache GC to 20 GB, and the two commands you would run before and after applying it.

10. **(Scenario)** A startup runs seven services on one VM with nightly backups. They want "to be like the big companies" and move to Kubernetes. Using the criteria table, say what you would ask them and when "stay on one host" is the right answer.

## 12. Practical assignment

**Scenario.** The Brewbase production VM filled up during a quiet Friday and a release failed. Recover the lab host without losing the order data, then write down how to stop it happening again.

**Requirements.**

1. Free space above 30 percent on the lab filesystem **without deleting the `pgdata` volume**: `check.sh` reads the marker from it.
2. Name, in `PREVENTION.md`, the three consumers of disk you found (logs, dangling images, build cache) with how you found each one and the command you used to free it.
3. `/etc/c12lab20/daemon.json` is valid JSON and sets `log-opts` with `max-size` and `max-file`, and `live-restore: true`; the lab daemon runs with it.
4. The `worker` was **recreated** after the restart and `docker inspect` shows its rotation options.
5. `PREVENTION.md` (100 to 250 words) lists the prevention measures: rotation, a build-cache limit, a scheduled filtered prune, a disk alert threshold and a rule for volumes; and one sentence answering "is this host a candidate for an orchestrator, and why or why not?" using the criteria of section 4.8.
6. `sudo bash check.sh` prints PASS for every check.

Acceptance: all checks pass, and a colleague can follow `PREVENTION.md` to configure a new host. Hints: `exercises/L20_hints.md`. Reference solution: `exercises/L20_solution.md`.

## 13. Lesson summary

- Docker's data root holds images, container layers, volumes, build cache and (by default) unrotated container logs. `docker system df` reports the first four; logs need `du` or the log path.
- `json-file` is the default driver and has **no size limit**; set `max-size` and `max-file` (or use `local`), as a daemon default and per service. Defaults apply to **new** containers only.
- `daemon.json` controls log defaults, `live-restore`, address pools, mirrors, `default-ulimits`, build-cache GC and `data-root`; validate it with `dockerd --validate`; some options need a restart, a few can be reloaded.
- Recover a full disk from the safest action to the riskiest, and check volumes before pruning; schedule filtered prunes and alert at 70 to 80 percent.
- Restart policies handle crashes and daemon starts but give no start order; applications retry dependencies, and a systemd unit can bring a Compose stack up in order.
- Single-host Compose deploys leave a gap; a health-gated replacement behind a proxy removes it by hand, within one host's limits.
- An orchestrator adds scheduling, cross-host self-healing, service discovery and managed rollouts; choose it by availability, scale, rollout and organisational criteria. Swarm is a niche option; the course continues with Kubernetes (C15).

**Next:** the course assessments combine everything: containerise a service, restore a broken stack, and optimise and harden an image with evidence. Kubernetes (C15) builds on all of it.

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the daemon configuration, logging drivers, `live-restore` and pruning pages. https://docs.docker.com/
- **Docker: Building best practices** (Docker Inc.): ephemeral containers and keeping images and cache lean. https://docs.docker.com/build/building/best-practices/
- **Podman documentation** (Podman project): the operating and systemd integration pages, for comparison with a daemon-based host. https://docs.podman.io/en/latest/
