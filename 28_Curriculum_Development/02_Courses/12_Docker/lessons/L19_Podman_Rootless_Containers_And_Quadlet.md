---
id: C12-L19
course: C12
module: C12-M7
title: Podman, rootless containers and Quadlet
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C12-L18]
environment: local-vm
cost: "Free. One Rocky Linux 9 virtual machine (or Ubuntu 24.04 with Podman) and public images."
tools: ["Podman 4.4 or newer (Podman 5.x recommended), with Quadlet", "Rocky Linux 9 VM with root access (sudo)", "systemd user services, loginctl", "Buildah and Skopeo (optional)", "curl"]
diagrams: [C12-D15]
labs: [C12-LAB19]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Podman, rootless containers and Quadlet

## 1. Lesson introduction

The Brewbase operations team has a security review. The finding is short: "Every container on the host is started by a root-owned daemon, and half the team can talk to its socket." The previous lesson showed why that socket is root-equivalent. Replacing Docker everywhere is not an option this quarter, but the team wants one internal service, the `orders-api` stand-in, to run in a way where a compromise of the container does not hand over the host, and where the service starts by itself when the machine boots, without a daemon and without anyone logging in.

Podman is built for exactly that. It runs containers **without a central daemon**, as an **unprivileged user**, and it hands the job of starting and restarting them to **systemd** through a feature called **Quadlet**. A rootless setup behaves differently from the Docker you know, and most of the differences show up as confusing failures: port 80 refused, a bind mount that "has permission" but cannot be read, a service that works while you are logged in and vanishes when you log out, a pull that dies with a message about UIDs. Those failures are the real content of this lesson, because each has a precise cause you can learn.

**The problem this lesson solves:** running containers with least privilege and making them survive reboots is a systems problem (users, namespaces, SELinux, systemd), not a Docker problem. Understanding the model lets you diagnose rootless failures from the symptom instead of by trial and error.

## 2. Prerequisites

- [C12-L18](L18_Container_Security_Basics_Hardening_Images_And_Runtime_Settings.md): non-root versus rootless, capabilities, and why the Docker socket is root-equivalent.
- C02-L07 and C02-L11 (the course's owner links): users and permissions, and systemd services, including `journalctl`. You will use `systemctl --user` and `loginctl`.
- SELinux awareness: Rocky Linux 9 runs it in enforcing mode by default. You need not know policy, only that files carry labels and that a mismatch denies access.

**Self-check:**

1. What does a UID map do? (It translates user IDs between two namespaces: a range of IDs inside maps to a range of IDs outside.)
2. What does `systemctl --user` manage? (The user's own systemd instance and the services under it, rather than system-wide services.)
3. What does SELinux do when a process tries to read a file whose label the policy does not allow it to read? (It denies the access, even when ordinary file permissions would allow it, and logs an AVC denial.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare Podman's daemonless, fork-exec model with Docker's client/daemon model and their security implications.
2. Run Brewbase services rootless with Podman, explaining subordinate UID/GID ranges and user-namespace mapping.
3. Manage containers as systemd services with Quadlet `.container` and `.pod` units.
4. Diagnose rootless-specific failures (low ports, bind-mount ownership, cgroup delegation, lingering).

## 4. Conceptual explanation

### 4.1 Two models: a daemon, or no daemon

With Docker, the `docker` command is only a client. Every request goes over a socket to `dockerd`, which runs as root and keeps all containers as its descendants (via containerd, a shim and `runc`, as you saw in the architecture lesson). If `dockerd` stops, the container supervision goes with it (unless `live-restore` is on). The socket is the single door, and it is a root door.

With Podman, `podman run` does the work itself. It **forks** a small monitor process called **conmon** for the container, and conmon starts the container's process through an OCI runtime (`crun` on current Red Hat family systems, or `runc`). When `podman run -d` returns, nothing of Podman remains except conmon, which is the container's parent: it keeps the container's streams and logs, records the exit code and survives the command that launched it. There is no always-on service and no API socket unless you start one on purpose (`podman system service` exposes a Docker-compatible API for tools that need it). State lives in the user's home (`~/.local/share/containers`), not in a daemon's memory.

Security consequences follow from the structure:

| Aspect | Docker (default) | Podman |
|---|---|---|
| Who starts containers | A root daemon | The invoking user's own process |
| Single point of failure | `dockerd` | None; each container has its own conmon |
| API socket | Always present, root-owned | Absent unless you enable it, and a rootless one is user-owned |
| Compromise via the socket | Root on host | Rights of that user only (rootless) |
| Restart and boot behaviour | Docker restart policies handled by the daemon | systemd (Quadlet) |
| Image and container storage | One system store | Per user (rootless) or system (rootful) |

Podman also runs **rootful** (as root, with `sudo`) when you need to; the model differences (no daemon, systemd integration) still apply. The rest of this lesson concentrates on **rootless**, where the security gain is largest.

### 4.2 CLI compatibility and where it ends

Podman's command line mirrors Docker's on purpose, so `podman run -d -p 8080:80 nginx`, `podman ps`, `podman logs`, `podman exec`, `podman build` work as you expect. Several bridges exist:

- `alias docker=podman` is the simplest. On Red Hat family distributions the package **`podman-docker`** provides a `docker` command that calls Podman and a `/var/run/docker.sock` path for tools that expect one.
- **`podman compose`** is a thin wrapper that runs an external **compose provider**: the real `docker-compose` (v2) pointed at Podman's API socket, or the separate Python project `podman-compose`. They are not identical to Docker Compose: check each feature you rely on (health-check-gated `depends_on`, profiles, `develop.watch`) before assuming it works.
- **Docker's API compatibility** via `podman system service` lets tools such as `docker compose` or IDE plugins talk to Podman.

Where it differs, differences matter:

- **Short image names.** `podman pull nginx` is ambiguous: which registry? Podman reads `/etc/containers/registries.conf` and may prompt for a choice or refuse in non-interactive mode. Write the **fully qualified name** (`docker.io/library/nginx:1.27-alpine`) in scripts, Compose files and Quadlet units.
- **Networking** differs for rootless containers (4.4).
- **Storage** is per user: an image pulled by `alice` is not visible to `bob` or to root.
- **Some Docker features** (Swarm, Docker-specific plugins) do not exist.

### 4.3 Rootless: subordinate IDs and the user namespace

A normal user cannot create users or change file owners, yet the container image contains files owned by many users (root, `nginx`, `www-data`). Rootless Podman solves this with a **user namespace** in which the container sees a full range of UIDs, while the host sees only the unprivileged ranges the user is allowed to use. The ranges are listed in two files:

```text
# /etc/subuid and /etc/subgid
brewops:100000:65536
```

Format: `user:first_id:count`. This line gives `brewops` 65,536 subordinate IDs, starting at 100000. The mapping, for a user whose own UID is 1001, is:

| Inside the container | On the host |
|---|---|
| UID 0 (root) | UID 1001, the user running Podman |
| UID 1 | 100000 |
| UID 2 | 100001 |
| UID *n* (n of 1 or more) | 100000 + n - 1 |

So "root in the container" is just the unprivileged user on the host. The kernel enforces this mapping; the setuid helpers `newuidmap` and `newgidmap` (package `shadow-utils`) install it, and they read `/etc/subuid` and `/etc/subgid` to know what the user may claim. **If the user has no entry in those files**, Podman cannot build a full mapping. Pulling or running an image that contains files owned by any non-root UID then fails with a message about insufficient UIDs or GIDs in the user namespace and a hint to check `/etc/subuid` and `/etc/subgid`. This is the classic first rootless failure on a hand-created account.

Two commands make the mapping visible:

```bash
podman unshare cat /proc/self/uid_map
podman unshare ls -ln ~/orders-data
```

`podman unshare` runs a command inside the same user namespace Podman uses. The first prints the mapping table (columns: inside ID, outside ID, length). The second lists files with their ID **as the container sees it**: files you own appear as UID 0. This is how you reason about **bind-mount ownership**: if the container process runs as UID 1000 inside, it appears on the host as UID `100000 + 999`, and a host directory owned by your own user (UID 1001, which appears as 0 in the container) is **not** writable by it. The fix is to set the owner **in the namespace**: `podman unshare chown 1000:1000 ~/orders-data`, which makes the host-side owner the mapped subordinate UID. A different tool for the same problem is `--userns=keep-id`, which maps your own host UID to the same number inside the container, handy for development bind mounts.

**Changed `subuid` after the first run?** Podman stores the mapping it used. After editing the files, run `podman system migrate` as that user so that the existing storage is reconfigured.

**Storage and kernel.** Rootless Podman keeps images in the user's home. It can use the kernel's overlay filesystem natively on recent kernels, or the userspace `fuse-overlayfs` where that is not possible; check `podman info` for the storage driver. Home directories with small quotas or network filesystems can break it.

**Resource limits and cgroup delegation.** Limits (`--memory`, `--cpus`, `--pids-limit`) are enforced with cgroups, and an unprivileged user may use a cgroup controller only if systemd has **delegated** it to the user's slice. On a cgroup v2 host, look at `cat /sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers`: the controllers listed are the ones available. If `cpu` or `memory` is missing, Podman warns that the limit is not supported and runs the container without it. The administrator can delegate more with a systemd drop-in for `user@.service` that sets `Delegate=` to the needed controllers; which controllers are delegated by default depends on the distribution and the systemd version.

### 4.4 Rootless networking and low ports

A rootless container cannot create a bridge, a virtual Ethernet pair or firewall rules on the host, because those need privileges. Instead, Podman gives the container a network namespace and connects it to the outside world through a **user-space networking helper**: **pasta** (the default from Podman 5.0) or **slirp4netns** (the earlier default). The helper copies packets between the container's namespace and the host; it is slower than a kernel bridge and has no address visible from the host: you reach a rootless container only through **published ports** (`-p 8080:80`), not by its container IP. Containers in the same user-defined Podman network can still reach each other by name.

**Low ports.** Linux reserves ports below 1024 for privileged processes. A rootless `-p 80:80` has to bind host port 80 as an ordinary user and is refused (the error mentions a permission or `bind: permission denied` or `rootlessport cannot expose privileged port 80`). Choices, in order of preference:

1. **Publish a high port** (`-p 8080:80`) and put a reverse proxy or a firewall redirect in front of it for users who must reach port 80.
2. **Lower the threshold** with the kernel setting `net.ipv4.ip_unprivileged_port_start`: `sudo sysctl -w net.ipv4.ip_unprivileged_port_start=80` for now, and a file in `/etc/sysctl.d/` to persist it. This lets **every** unprivileged process on the host bind ports from that number up, which is a host-wide decision; do it deliberately.
3. Run that one container rootful. This gives up the rootless benefit for it.

The port **inside** the container is a separate matter: root inside the container is an ordinary user outside, but inside its own network namespace it may bind any port, so `nginx` listening on 80 inside is fine.

### 4.5 Pods, and a bridge to Kubernetes

A **pod** is a group of containers that share a network namespace (and optionally others), the same idea as a Kubernetes Pod. Podman supports them natively:

```bash
podman pod create --name brew -p 8080:80
podman run -d --pod brew --name web docker.io/library/nginx:1.27-alpine
podman run -d --pod brew --name sidecar docker.io/library/busybox:1.36 sleep 3600
```

The two containers share `localhost`: the sidecar can reach the web server on `127.0.0.1:80`. The port is published once, on the pod. Two commands translate between Podman and Kubernetes:

- `podman kube generate brew > brew.yaml` writes a Kubernetes manifest describing the pod and its containers.
- `podman kube play brew.yaml` creates pods and containers from a Kubernetes manifest.

This is a **learning bridge**: the generated YAML is a starting point, not a production manifest (it carries local details and lacks resource requests, probes and policies). C15 covers Kubernetes properly. (Older material uses `podman generate kube` and `podman play kube`; the `kube` forms above are current.)

### 4.6 Quadlet: containers as systemd services

You could write a systemd unit by hand that calls `podman run`, and people did, but the unit is long and easy to get wrong. **Quadlet** is a generator that ships with Podman (4.4 and later): you write a short declarative file, and at `systemctl daemon-reload` the generator converts it into a real systemd service. The rootless location is `~/.config/containers/systemd/`; for rootful containers it is `/etc/containers/systemd/`. The file extension selects the kind of object:

| Extension | Describes | Generated service |
|---|---|---|
| `.container` | A container | `NAME.service` |
| `.volume` | A named volume | `NAME-volume.service` |
| `.network` | A user-defined network | `NAME-network.service` |
| `.pod` | A pod | `NAME-pod.service` |
| `.kube` | A Kubernetes YAML to `kube play` | `NAME.service` |

A complete container unit for the lab's service looks like this:

```ini
# ~/.config/containers/systemd/orders-api.container
[Unit]
Description=Brewbase orders-api (stand-in)
After=network-online.target
Wants=network-online.target

[Container]
Image=docker.io/library/nginx:1.27-alpine
ContainerName=orders-api
PublishPort=8080:80
Volume=%h/orders-data:/usr/share/nginx/html:ro,Z
Environment=TZ=UTC
HealthCmd=wget -q -O /dev/null http://127.0.0.1/healthz
HealthInterval=30s

[Service]
Restart=always
TimeoutStartSec=300

[Install]
WantedBy=default.target
```

Reading it: `[Container]` is the Quadlet-specific part and its keys map to `podman run` options (`Image`, `PublishPort` is `-p`, `Volume` is `-v`, `Environment` is `-e`, `HealthCmd` is `--health-cmd`). `%h` is the systemd specifier for the user's home directory. `[Service]` and `[Unit]` are ordinary systemd sections, so `Restart=always` is how you get restart behaviour (there are no Docker restart policies to forget). `TimeoutStartSec=300` allows time for the first image pull. `[Install] WantedBy=default.target` makes the generated service start with the user's systemd instance, which is what "start at boot" means for a user service (see 4.7).

Work with it like any service:

```bash
systemctl --user daemon-reload          # runs the generator and picks up changes
systemctl --user start orders-api.service
systemctl --user status orders-api.service
journalctl --user -u orders-api.service -e
podman ps
```

You do not run `systemctl enable` for Quadlet units: the `[Install]` section is honoured by the generator and the unit is "enabled" automatically. To see what the generator produced, `systemctl --user cat orders-api.service` prints the generated unit; a syntax error in your `.container` file shows up as a missing service, and you can print the generator's complaints with the Quadlet binary in dry-run mode (`/usr/libexec/podman/quadlet -dryrun -user`; the path can differ by distribution). Other useful keys: `Network=brew.network` to join a Quadlet-defined network, `Volume=orders-data.volume:/data` to use a Quadlet-defined volume, `AutoUpdate=registry` with `podman auto-update` to pull and restart when the tag has changed (use it with immutable tags from L16 in mind), `Pod=brew.pod` to place the container in a pod, and `Secret=` to use Podman secrets.

### 4.7 Lingering: services that outlive your login

A user's systemd instance (the **user manager**) normally exists only while the user has a session. Log out and it stops, and the containers it runs stop with it. That is why a rootless service can "work in my terminal" and be dead after reboot: after a reboot nobody has logged in, so the user manager, and the service, never start.

`loginctl enable-linger USER` tells systemd to start the user manager at boot and keep it running with no login. Check with:

```bash
loginctl show-user brewops -p Linger
```

```text
Linger=yes
```

Lingering is a per-user setting, needs administrator rights to set for another user, and is a deliberate choice: the user's services now run all the time. Rootless services meant to survive reboot **need it**; rootless development containers usually do not.

### 4.8 Buildah, Skopeo and rootless Docker

Podman is one of a family of tools that split the container job into pieces:

- **Buildah** builds OCI images without a daemon: `buildah bud` reads a Dockerfile (a "Containerfile") like `podman build`, and it can also build step by step from a shell script, without any Dockerfile.
- **Skopeo** inspects and copies images between registries and local formats without pulling them into a daemon. You used it in the registry lab: `skopeo inspect docker://...`, `skopeo copy docker://... dir:...`.
- **Rootless Docker** is the Docker-side equivalent of what you just learned: the Docker daemon itself runs as an unprivileged user (installed with the `dockerd-rootless-setuptool.sh install` script from the Docker package), listens on `$XDG_RUNTIME_DIR/docker.sock`, and depends on the same `/etc/subuid` and `/etc/subgid` entries and `newuidmap`. It has the same rootless limits (low ports, user-space networking, cgroup delegation) and keeps the Docker client workflow, with `DOCKER_HOST=unix://$XDG_RUNTIME_DIR/docker.sock`. Choose it when the team wants Docker tooling and the security of rootless; choose Podman when you want no daemon and systemd integration.

## 5. Architecture and working principles

### 5.1 The two models and the user namespace

The diagram puts the Docker daemon model and the Podman fork-exec model side by side, and shows how a rootless user namespace maps IDs.

```mermaid
%% C12-D15 Docker daemon model vs Podman fork-exec and rootless user namespaces
%% Used in: C12-L19. Alt text: Two side-by-side models. In the Docker model a client talks over a root-owned socket to the dockerd daemon, which calls containerd and runc to start containers that are all children of the daemon tree. In the Podman model the podman command forks a conmon monitor per container which runs crun; no daemon is involved, and in rootless mode a user namespace maps container root to the unprivileged host user and container IDs 1 and up to the subordinate ID range from etc subuid.
flowchart LR
    subgraph DOCKER["Docker: client and daemon"]
        DC["docker CLI<br/>(user, in the docker group)"] -->|"/var/run/docker.sock<br/>owned by root"| DD["dockerd<br/>runs as root, always on"]
        DD --> DCT["containerd"]
        DCT --> DSH["containerd-shim"]
        DSH --> DR["runc"]
        DR --> DP["container process"]
    end
    subgraph PODMAN["Podman: fork and exec, no daemon"]
        PC["podman CLI<br/>(runs as the user)"] -->|"fork and exec"| PM["conmon<br/>one per container"]
        PM --> PR["crun or runc"]
        PR --> PP["container process"]
        PC -. "optional" .-> PS["podman system service<br/>Docker-compatible API socket"]
        SD["systemd user manager<br/>(Quadlet units)"] -->|"starts"| PC
    end
    subgraph USERNS["Rootless user namespace mapping"]
        U0["container UID 0"] --> H0["host UID 1000<br/>the user who ran podman"]
        U1["container UID 1 to N"] --> H1["host subordinate range<br/>from /etc/subuid, e.g. 100000 and up"]
    end
    PP -. "rootless: runs inside" .-> USERNS
```

*Figure C12-D15. Docker routes every request through a root-owned socket to a root daemon; Podman forks a monitor per container as the invoking user, and rootless mode maps container IDs onto the user's own ID and a subordinate range.*

1. In the Docker model the `docker` command only sends API requests over `/var/run/docker.sock`. The daemon, running as root, passes work to containerd, a shim and `runc`. Everything the user starts is created by root.
2. In the Podman model the `podman` command itself creates the container: it forks `conmon`, which starts the process through `crun` or `runc`. No other process is needed; the optional API service exists only for compatibility.
3. systemd's **user manager** starts Podman for Quadlet services, so supervision, restarts and ordering are systemd's job.
4. In rootless mode the container's process runs inside a **user namespace**. Container UID 0 is the host user; container UIDs 1 and up map to the subordinate range in `/etc/subuid`.
5. A compromise inside the container therefore holds the host user's rights and, for file access, the rights of the mapped subordinate IDs: it cannot touch other users' files or system files.

**Alt text:** a Docker client and root daemon chain on one side, a Podman fork-exec chain with a systemd user manager on the other, and the rootless UID mapping to the host user and subordinate range.

### 5.2 Rootless failures, by symptom

| Symptom | Cause | Check | Fix |
|---|---|---|---|
| Pull or run fails with `potentially insufficient UIDs or GIDs available in user namespace` | No (or too small) range in `/etc/subuid` and `/etc/subgid` | `grep USER /etc/subuid /etc/subgid` | `usermod --add-subuids 100000-165535 --add-subgids 100000-165535 USER`, then `podman system migrate` as that user |
| `rootlessport cannot expose privileged port 80` / `bind: permission denied` | Host port below 1024 | `sysctl net.ipv4.ip_unprivileged_port_start` | Publish a high port, or lower the sysctl deliberately |
| Container starts but cannot read its bind mount (403, `Permission denied`) on a SELinux host | The files carry a label the container may not read | `ls -Z`; `ausearch -m avc -ts recent` | Add `:Z` (private label) or `:z` (shared label) to the volume |
| Container can read but not write a bind mount | Directory owned by a host UID that does not map to the container user | `podman unshare ls -ln DIR` | `podman unshare chown UID:GID DIR`, or `--userns=keep-id` |
| Service runs while logged in, gone after reboot or logout | Lingering disabled | `loginctl show-user USER -p Linger` | `sudo loginctl enable-linger USER` |
| `--memory` or `--cpus` ignored, with a warning | Controller not delegated to the user | `cat .../user@UID.service/cgroup.controllers` | A `Delegate=` drop-in for `user@.service` |
| `systemctl --user` says `Failed to connect to bus` | No user manager or session (e.g. after `su`, or lingering off and not logged in) | `loginctl user-status USER` | Log in properly (SSH, console), enable lingering, or use `systemctl --machine=USER@.host --user` as root |
| `.container` file not turning into a service | Syntax or location error | `quadlet -dryrun -user` output | Fix the key named in the message; put the file in `~/.config/containers/systemd/` |

Remember the two SELinux volume suffixes: **`:z`** relabels the content so that **several** containers can share it; **`:Z`** gives a label private to **this** container. Never use either on system directories such as `/home` itself or `/usr`; relabelling them breaks the host. The directory you mount should be one made for the container.

## 6. Real-world engineering examples

**Example 1: the hand-made service account.** An administrator creates a user `svc-orders` with `useradd --system` for a background service. Podman fails at the first pull with the insufficient-UIDs message, because system accounts get no subordinate ranges. She reads `/etc/subuid`, adds a range with `usermod --add-subuids ... --add-subgids ...`, runs `podman system migrate` as that user and the pull succeeds. She also sets a login shell and a home directory, since rootless Podman and a user systemd manager both need them. Lesson: the account that runs rootless containers needs a **range**, a **home** and, for services, **lingering**.

**Example 2: "it worked until the weekend".** A developer sets up a rootless service by starting a container with `podman run -d` inside an SSH session. It runs for days. After the host patches and reboots on Sunday, it is gone. The developer converts the container to a Quadlet `.container` unit with `Restart=always` and `WantedBy=default.target`, enables lingering for the account, and reboots on a Tuesday afternoon on purpose to prove it. Lesson: "start at boot" is a property you test by rebooting, not by reading configuration.

**Example 3: the compliance question.** An auditor asks whether a container compromise would give root on the host. For the Docker hosts the honest answer is "it depends on the container's flags and the daemon". For the rootless Podman service the answer is "the attacker has the rights of one unprivileged account whose ID range does not overlap any other user", with the evidence in `/etc/subuid`, `podman unshare cat /proc/self/uid_map` and the process list showing the owner. Lesson: rootless changes the **default** blast radius, which is easier to defend than a collection of flags.

**Example 4: the reverse proxy in front.** A team needs the service on port 443. Instead of lowering `ip_unprivileged_port_start` for the whole host, they run the rootless container on port 8443 and let the existing host reverse proxy (running as its own service) terminate TLS on 443 and forward to it. Lesson: choose the narrowest way to cross the privileged-port boundary.

*These are illustrative scenarios, not reports about named organisations.*

## 7. Technical demonstration

The commands run on a **Rocky Linux 9** virtual machine, as an ordinary user with `sudo` rights, in a real login session (console or SSH). They also work on Ubuntu 24.04 with Podman installed, except that SELinux is not enforcing there, so the `:Z` demonstration in 7.4 shows no difference. Version numbers and IDs will differ.

### 7.1 Install and look around

```bash
sudo dnf install -y podman
podman --version
podman info --format '{{.Host.Security.Rootless}} {{.Store.GraphDriverName}} {{.Host.NetworkBackend}}'
grep "^$USER:" /etc/subuid /etc/subgid
getenforce
```

```text
podman version <version>
true overlay netavark
/etc/subuid:<user>:100000:65536
/etc/subgid:<user>:100000:65536
Enforcing
```

The `podman info` line shows that you are rootless, the storage driver and the network backend (the user-space helper that rootless containers use is reported separately in `podman info`). `grep` shows your subordinate ranges. `getenforce` prints the SELinux mode.

### 7.2 Root in the container, an ordinary user on the host

```bash
podman run --rm docker.io/library/busybox:1.36 id
podman run -d --name sleeper docker.io/library/busybox:1.36 sleep 600
ps -o user:12,pid,args -C sleep
podman unshare cat /proc/self/uid_map
podman rm -f sleeper
```

```text
uid=0(root) gid=0(root) groups=0(root)
USER            PID COMMAND
<your user>   <pid> sleep 600
         0       <your uid>          1
         1       100000      65536
```

Inside the container the process is root. On the host the same process belongs to **you**. The map lists two lines: container UID 0 maps to your UID (length 1), and container UIDs 1 to 65536 map to 100000 and up.

### 7.3 Low ports, and the high-port answer

```bash
podman run --rm -p 80:80 docker.io/library/nginx:1.27-alpine
podman run -d --name web -p 8080:80 docker.io/library/nginx:1.27-alpine
curl -sI http://127.0.0.1:8080/ | head -n 1
podman rm -f web
```

```text
Error: rootlessport cannot expose privileged port 80, you can add 'net.ipv4.ip_unprivileged_port_start=80' to /etc/sysctl.conf (currently 1024), or choose a larger port number (>= 1024): listen tcp 0.0.0.0:80: bind: permission denied
HTTP/1.1 200 OK
```

The error message names both ways out. The wording differs between versions (with the `pasta` network helper it may read `bind: permission denied` only), but the cause is the same.

### 7.4 Bind mounts: SELinux label and ownership

```bash
mkdir -p ~/data && echo ok > ~/data/healthz
podman run --rm -v ~/data:/data docker.io/library/busybox:1.36 cat /data/healthz
podman run --rm -v ~/data:/data:Z docker.io/library/busybox:1.36 cat /data/healthz
```

```text
cat: can't open '/data/healthz': Permission denied
ok
```

On an enforcing SELinux host the first command is denied even though the file permissions look fine, because the file's label (`user_home_t`) is not one a container process may read. `:Z` relabels the directory for **this** container only, and the second command works. (`ls -Zd ~/data` shows the label before and after.) Next, ownership:

```bash
podman run --rm --user 1000:1000 -v ~/data:/data:Z docker.io/library/busybox:1.36 touch /data/new
podman unshare chown 1000:1000 ~/data
podman run --rm --user 1000:1000 -v ~/data:/data:Z docker.io/library/busybox:1.36 touch /data/new
ls -ldn ~/data
```

```text
touch: /data/new: Permission denied
drwxr-xr-x. 2 100999 100999 ... /home/<user>/data
```

The first `touch` fails because the directory belongs to **you**, which the container sees as UID 0, not 1000. `podman unshare chown 1000:1000` sets the owner as the container sees it; on the host `ls -ldn` shows the mapped number 100999 (100000 + 1000 - 1). The second `touch` succeeds.

### 7.5 A pod and a Kubernetes manifest

```bash
podman pod create --name brew -p 8081:80
podman run -d --pod brew --name web docker.io/library/nginx:1.27-alpine
podman run --rm --pod brew docker.io/library/busybox:1.36 wget -q -O - http://127.0.0.1/ | head -n 3
podman kube generate brew > ~/brew.yaml
head -n 12 ~/brew.yaml
podman pod rm -f brew
```

The `busybox` container reaches nginx on `127.0.0.1:80`, because both are in the pod's shared network namespace. `podman kube generate` writes YAML with `kind: Pod`, the containers, and the published port; reading it is a good preview of C15.

### 7.6 The Quadlet unit

Create the data directory and the unit shown in section 4.6:

```bash
mkdir -p ~/orders-data ~/.config/containers/systemd
echo ok > ~/orders-data/healthz
# write ~/.config/containers/systemd/orders-api.container with the content from 4.6, then:
systemctl --user daemon-reload
systemctl --user start orders-api.service
systemctl --user status orders-api.service --no-pager | head -n 5
curl -s http://127.0.0.1:8080/healthz
podman ps --format '{{.Names}} {{.Status}}'
```

```text
● orders-api.service - Brewbase orders-api (stand-in)
     Loaded: loaded (/home/<user>/.config/containers/systemd/orders-api.container; generated)
     Active: active (running) since ...
ok
orders-api Up 3 seconds (healthy)
```

`Loaded: ... generated` shows that systemd's service came from the Quadlet file. Stop the service with `systemctl --user stop orders-api.service`; the container is removed with it, which is the intended lifecycle.

### 7.7 Prove it survives a reboot

```bash
loginctl show-user "$USER" -p Linger
sudo loginctl enable-linger "$USER"
loginctl show-user "$USER" -p Linger
sudo reboot
# after the reboot, WITHOUT logging in to the machine from a terminal, from another host:
curl -s http://<vm-address>:8080/healthz
```

```text
Linger=no
Linger=yes
ok
```

If the last request answers `ok` while nobody has logged in, the service is independent of your session. (The VM's firewall must allow port 8080 for a request from another host; testing on the VM itself after logging back in does not prove the point, because the login would start the user manager.)

### 7.8 Buildah and Skopeo, briefly

```bash
skopeo inspect docker://docker.io/library/busybox:1.36 | head -n 8
buildah from docker.io/library/busybox:1.36
buildah images
```

`skopeo inspect` reads the registry's manifest and config without pulling any layer. `buildah from` creates a working container from an image so that you can script changes (`buildah run`, `buildah copy`, `buildah commit`), with no daemon and no Dockerfile.

**Common errors.** `Error: short-name "nginx" did not resolve to an alias and no unqualified-search registries are defined` means you used a short name and the registries file lists no search registry: write the full name. `Failed to connect to bus: No such file or directory` from `systemctl --user` means there is no user manager for your session (you used `su`, or `sudo -u`): log in properly, or use `systemctl --machine=USER@.host --user ...` from root. `Error: ... cannot find UID/GID for user ...: no subuid ranges found` is the missing-range problem of 4.3. `Unit orders-api.service not found` means the Quadlet file is not in the right folder, has the wrong extension or has a syntax error.

## 8. Hands-on lab

**C12-LAB19: Break the machine: rootless orders-api will not start at boot** (tier: local-vm, free, about 75 to 100 minutes including a reboot). Full instructions: `labs/LAB19_Break_The_Machine_Rootless_Orders_Api_Will_Not_Start_At_Boot/README.md`.

Summary: on a **disposable Rocky Linux 9 VM**, `setup.sh` (as root) creates the account `brewops` and a Quadlet-managed rootless `orders-api` unit with four seeded faults: no subordinate ID range, host port 80 for a rootless publish, a bind mount without `:Z` under SELinux, and lingering disabled. You read the symptoms, fix each fault, **reboot** and confirm that the service is active and `/healthz` answers 200 with nobody logged in. `check.sh` verifies the final state as root. This lab is `partial`: the scripted part runs on a VM with systemd, but the reboot proof is yours.

Quick start (on the VM, as a user with sudo):

```bash
cd labs/LAB19_Break_The_Machine_Rootless_Orders_Api_Will_Not_Start_At_Boot
sudo bash setup.sh             # creates user brewops and the broken unit
sudo bash check.sh             # fails: the faults are real
# diagnose as brewops (sudo machinectl shell brewops@ or ssh), fix, then:
sudo bash check.sh             # passes when all four are fixed
sudo reboot                    # then confirm: curl http://127.0.0.1:8080/healthz
```

`sudo bash solution.sh` applies the reference fixes; `sudo bash cleanup.sh` removes the user and the files. **Status:** the scripts are syntax-checked only. They have not been run on a Rocky Linux VM, and the exact wording of Podman's error messages may differ from this lesson.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Pull fails with `insufficient UIDs or GIDs` | No subordinate range | Add ranges to `/etc/subuid` and `/etc/subgid`, then `podman system migrate` as the user |
| `rootlessport cannot expose privileged port 80` | Host port below 1024 | `PublishPort=8080:80`, or lower the sysctl deliberately |
| 403 or `Permission denied` for the bind mount on Rocky | SELinux label on the bind mount | `Volume=...:Z` in the unit (private) or `:z` (shared) |
| Works after `systemctl --user start`, gone after reboot | Lingering off | `sudo loginctl enable-linger USER` |
| `systemctl --user` fails with `Failed to connect to bus` | You switched user with `su` or `sudo -u`, so no user session exists | Use `machinectl shell USER@`, SSH, or `systemctl --machine=USER@.host --user` as root |
| Quadlet file ignored | Wrong folder or extension, or an invalid key | `~/.config/containers/systemd/NAME.container`; run the Quadlet binary with `-dryrun -user` |
| Service starts, then restarts in a loop | The container exits (wrong command or health check) | `journalctl --user -u NAME -e`; `podman logs NAME` |
| `podman` says it cannot use `--memory` | cgroup controller not delegated | Delegate through a `user@.service` drop-in, or accept no limit |
| Image pull works for root but not for the user (or the reverse) | Storage is per user | Pull as the user that runs the service, or let the unit pull it (it does at first start) |
| `:Z` on a directory like `/home/user` | Relabels far too much | Use a dedicated directory for the container |

**Debugging method for a rootless service that will not start:** (1) `systemctl --user status NAME` and `journalctl --user -u NAME -e` for the first error; (2) run the same container by hand with `podman run` to see Podman's own message; (3) check the ID map (`/etc/subuid`), then ports, then the label (`ausearch -m avc`) and ownership (`podman unshare ls -ln`), then lingering. The order goes from "cannot start at all" to "starts but fails later" to "works until reboot".

**Debugging the lab check.** `FAIL subuid range present` means no line for `brewops` in both `/etc/subuid` and `/etc/subgid`. `FAIL unit publishes a port of 1024 or more` means `PublishPort` still uses host port 80. `FAIL bind mount carries a Z or z label` means the `Volume=` line lacks the suffix. `FAIL lingering enabled` means `loginctl show-user brewops -p Linger` is not `yes`. `FAIL service active` or `FAIL healthz returns 200` after the first four pass: read `journalctl` for the service as in the method above.

## 10. Best practices

- **Prefer rootless** for services that do not need privileged host access; it changes the default blast radius.
- **Give service accounts a real home, a subordinate range and, for services, lingering**; document them as part of the host build.
- **Always use fully qualified image names** and immutable tags or digests in scripts and units.
- **Publish high ports** and let a reverse proxy or firewall rule handle 80 and 443; change `ip_unprivileged_port_start` only as a conscious host-wide decision.
- **Label bind mounts** with `:Z` (private) or `:z` (shared) on SELinux hosts, and mount dedicated directories, never system or home roots.
- **Set the owner inside the namespace** (`podman unshare chown`) or use `--userns=keep-id` rather than `chmod 777`.
- **Manage services with Quadlet** and `systemctl --user`; keep the `.container` files in version control.
- **Test "starts at boot" by rebooting,** and verify from outside with nobody logged in.
- **Keep Compose features in mind:** check that your Compose file works with the provider you choose before migrating.
- **Do not weaken SELinux** to fix a mount; fix the label.

## 11. Knowledge check

Answers are in `exercises/L19_answers.md`.

1. **(Multiple choice)** In rootless Podman, what does container UID 0 correspond to on the host? a) host UID 0  b) the UID of the user who ran Podman  c) the first subordinate UID, 100000  d) UID 65534

2. **(Multiple choice)** Which single change makes a rootless Quadlet service start at boot without a login? a) `Restart=always`  b) `WantedBy=multi-user.target`  c) `loginctl enable-linger USER`  d) `podman system service`

3. **(Conceptual)** Explain the difference between Docker's client/daemon model and Podman's fork-exec model, and name one security implication and one operational implication.

4. **(Scenario)** `/etc/subuid` contains `brewops:100000:65536`. A container process runs as UID 1000 inside a rootless container started by `brewops` (host UID 1001). Which host UID does that process have, and who owns a host file that the container sees as owned by root?

5. **(Scenario)** A rootless container fails with `rootlessport cannot expose privileged port 80`. List three ways to serve users on port 80, and say which you would choose for a single internal service and why.

6. **(Scenario)** On a Rocky Linux host a container can start but gets `Permission denied` when reading a bind-mounted directory owned by the same user. Permissions look correct. What is the likely cause, how do you confirm it, and what is the fix? What must you never do to "make it work"?

7. **(Conceptual)** A Quadlet service runs after `systemctl --user start` but is gone after a reboot. Explain why, and how to confirm and fix it.

8. **(Conceptual)** Which Quadlet file extensions exist, and what service name does `orders-api.container` generate? How do you see the unit that Quadlet generated?

9. **(Practical)** Write the commands to (a) show the UID mapping a rootless container uses, (b) make a host directory writable by a container process running as UID 1000, and (c) print the Podman storage driver.

10. **(Conceptual)** When would you choose rootless Docker instead of Podman, and what rootless limits do both share?

## 12. Practical assignment

**Scenario.** The Brewbase security review wants the internal `orders-api` stand-in to run rootless and come back by itself after the monthly patch reboot. A colleague built it, and it fails four different ways. Fix it and document it so the next host can be built right the first time.

**Requirements.**

1. After the fixes and a reboot, `systemctl --machine=brewops@.host --user is-active orders-api.service` prints `active` and `curl http://127.0.0.1:8080/healthz` returns HTTP 200, with nobody logged in as `brewops`.
2. `/etc/subuid` and `/etc/subgid` each contain a range of at least 65536 IDs for `brewops`, and no other user's range overlaps it.
3. The unit publishes a host port of 1024 or higher, labels its bind mount with `:Z`, and uses a fully qualified image name.
4. Lingering is enabled for `brewops`.
5. SELinux remains in enforcing mode, and no `--privileged`, `seccomp=unconfined` or `label=disable` setting appears anywhere.
6. `/home/brewops/RUNBOOK.md` (150 to 300 words) lists, for each of the four faults, the symptom you saw, the command that found the cause and the fix, and ends with a five-line "host build checklist" for the next rootless service.
7. `sudo bash check.sh` prints PASS for every check.

Acceptance: all checks pass, and the reboot proof is recorded (the `uptime` or `who -b` line and the `curl` result in the runbook). Hints: `exercises/L19_hints.md`. Reference solution: `exercises/L19_solution.md`.

## 13. Lesson summary

- Docker is a client plus a root daemon; Podman forks a conmon monitor per container and has no daemon. The security gain is the absence of a root-owned API socket; the operational gain is systemd supervision.
- Podman's CLI mirrors Docker's, with caveats: fully qualified image names, per-user storage, and `podman compose` being a wrapper around a provider with feature differences.
- Rootless containers use a user namespace: container UID 0 is the host user, and other IDs map to the ranges in `/etc/subuid` and `/etc/subgid`. A missing range breaks pulls of images with non-root files.
- Rootless networking uses a user-space helper (pasta or slirp4netns); ports below 1024 are refused unless you publish a high port or lower `ip_unprivileged_port_start`.
- Bind mounts need a correct SELinux label (`:Z` private, `:z` shared) and an owner that maps into the container (`podman unshare chown`, or `--userns=keep-id`).
- Quadlet `.container`, `.volume`, `.network`, `.pod` and `.kube` files in `~/.config/containers/systemd/` become systemd services at `daemon-reload`; a user service survives reboot only with `loginctl enable-linger`.
- cgroup limits in rootless mode need delegated controllers. Buildah builds and Skopeo copies images without a daemon; rootless Docker is the Docker-side equivalent.
- Diagnose in order: the first error in the journal, then IDs, ports, labels, ownership and lingering.

**Next:** C12-L20 turns to operating a container host: logs, disk, restart behaviour, and the road to orchestration.

## 14. Further learning

All optional.

- **Podman documentation** (Podman project): installation, rootless tutorial, the `podman-systemd.unit` manual page for Quadlet, and the Docker compatibility notes. https://docs.podman.io/en/latest/
- **Docker documentation** (Docker Inc.): the rootless mode page for the Docker-side equivalent. https://docs.docker.com/
- **OWASP Docker Security Cheat Sheet** (OWASP Foundation): rootless mode and user namespaces in the context of the other hardening controls. https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html
