---
id: C12-L03
course: C12
module: C12-M1
title: Docker architecture, containerd, runc and the OCI standards
level: intermediate
type: mixed
estimated_minutes: 105
prerequisites: [C12-L02]
environment: local-vm
cost: "Free. An Ubuntu 24.04 VM with Docker Engine; the offline part needs only Python 3."
tools: ["Ubuntu Server 24.04 LTS with Docker Engine (from C12-L01)", "ctr and runc (installed with Docker's containerd.io package)", "curl, jq, Python 3"]
diagrams: [C12-D04]
labs: [C12-LAB03]
deprecations: [DEP-02, DEP-50]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Docker architecture, containerd, runc and the OCI standards

## 1. Lesson introduction

A Brewbase engineer reads that "Kubernetes removed Docker" and asks, worried: "Our pipeline builds images with Docker. Will our images stop running?" Another has a different problem: on a new test machine `docker ps` shows nothing, although the application is running. A third wonders why `docker` works on her laptop and fails on a colleague's server with a message about a socket.

All three questions have the same root. "Docker" is not one program. It is a client, a daemon, a container manager, a low-level runtime and a set of open standards, and different tools use different parts of that stack. Once you can name the parts and the order in which they are called, these questions have short answers.

In lesson C12-L02 you built a container by hand with about twenty commands. In this lesson you will see which programs do that work when you type `docker run`, follow one container from the command line down to the kernel, and read the open standards (the Open Container Initiative, or OCI) that make images portable between engines. You will also learn what exactly the Kubernetes dockershim removal changed, and what it did not.

**The problem this lesson solves:** without a map of the stack you cannot tell which component to inspect when something fails, and you cannot judge claims like "Docker is deprecated" or "this image only works with Docker". With the map, you debug at the right layer.

## 2. Prerequisites

- C12-L02: namespaces, cgroups and overlayfs, and the eight-step recipe for a hand-made container.
- C12-L01: Docker Engine installed on an Ubuntu 24.04 VM, with `docker run`, `ps`, `stop` and `rm` working.
- Basic JSON reading, and `jq` (install with `sudo apt-get install -y jq`) or Python 3 for the lab.

**Self-check:**

1. Which kernel features does a container combine? (Namespaces, cgroups, and a layered root filesystem; plus capabilities and seccomp.)
2. What is the exit status of a process killed by SIGKILL? (137.)
3. What is a Unix socket? (A file-like endpoint for communication between processes on the same host, addressed by a path instead of an IP address and port.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Trace a `docker run` command through the CLI, the dockerd API, containerd, the shim and runc.
2. Describe the OCI image, runtime and distribution specifications and why they make images portable across engines.
3. Inspect running containers below Docker with `ctr` and `runc` and relate what you see to namespaces and cgroups.
4. Explain why Kubernetes removed dockershim and why images built with Docker still run on containerd and CRI-O.

## 4. Conceptual explanation

### 4.1 Client and server

The `docker` command is only a **client**. It does very little itself: it turns your command into an HTTP request and sends it to a **server**, the Docker daemon `dockerd`, over a local Unix socket at `/var/run/docker.sock` (a link to `/run/docker.sock`). The request-and-response interface is the **Docker Engine API**, a REST API with JSON bodies.

That split explains several everyday facts:

- You need permission on the socket to use Docker. Group membership of `docker` grants it (C12-L01 section 5.2).
- Anything that can speak HTTP to the socket can do what the CLI does. Tools such as CI agents and dashboards talk to the API directly.
- The client can talk to a daemon on **another machine**. A **docker context** stores where and how to connect: `docker context ls` lists them, `docker context use <name>` switches, and `docker -H ssh://user@host ps` runs one command against a remote daemon over SSH.
- If the daemon is stopped, `docker version` still prints the client part and then an error. The client is fine; the server is missing.

Treat the socket like a root password. Mounting `/var/run/docker.sock` into a container (a common trick for "Docker in Docker" in CI) hands that container full control of the host's Docker.

### 4.2 The components below the CLI

When dockerd receives "create and start this container", it does not start processes itself. It delegates to lower layers. From top to bottom:

| Component | Role | Interface |
|---|---|---|
| **docker CLI** | Parses your command, calls the API | HTTP over `/var/run/docker.sock` |
| **dockerd** | Docker-specific features: images, builds, networks, volumes, the Engine API, logging drivers, Swarm | gRPC to containerd |
| **containerd** | Industry-standard **container manager**: pulls and stores images, manages snapshots (layers), creates and supervises containers | gRPC on `/run/containerd/containerd.sock` |
| **containerd-shim-runc-v2** | A small process per container (or per group of containers in Kubernetes): the parent of the container's processes, holds stdio, reports the exit code, survives a containerd restart | ttrpc to containerd |
| **runc** | Low-level **OCI runtime**: reads a configuration file, creates the namespaces and cgroups, sets up the root filesystem, starts the process, then **exits** | command-line tool |
| **the container process** | Your application | Linux kernel |

Two details are easy to miss. First, **runc exits after starting the container**; it is not a long-lived supervisor. The shim stays as the parent so that the container survives restarts of dockerd and containerd, which is why you can upgrade Docker without stopping your containers if live restore is enabled. Second, in Kubernetes the same containerd and runc run containers with **no dockerd at all**.

The current containerd major version is 2.x. Docker Engine's packages bundle a containerd release, and `docker version` shows which one. (containerd 1.x is deprecated for Kubernetes: Kubernetes 1.35 is the last release that supports it, and later releases need containerd 2.x or CRI-O.)

### 4.3 Where images live: two image stores

dockerd stores images in one of two ways. The classic way is the **graph driver**, most often `overlay2`, managed by dockerd itself under `/var/lib/docker`. Newer Docker Engine releases can use the **containerd image store**, where containerd keeps images and snapshots (and, on recent releases, new installations use it by default). The containerd store supports multi-platform images and OCI features more directly. You can tell which you have from `docker info`: with the classic driver you see `Storage Driver: overlay2`; with the containerd store you see `Storage Driver: overlayfs` and a line `driver-type: io.containerd.snapshotter.v1`. Both use overlayfs underneath (C12-L02), and both produce and consume the same OCI images. Commands in this course work with either; where output differs, a note says so.

### 4.4 The OCI standards

By 2015 several companies were building container tools, and there was a risk that each would use its own incompatible image format. The **Open Container Initiative (OCI)**, a project of the Linux Foundation, wrote open specifications. There are three that matter to you.

**Image specification.** Defines what an image is on disk and on the wire:

- A **layer** is a tar archive of filesystem changes (often compressed with gzip or zstd), identified by its **digest**, the SHA-256 hash of its bytes, written `sha256:<64 hex characters>`.
- An **image config** is a JSON document with the default command, environment, user, the list of layer hashes (`rootfs.diff_ids`) and build history.
- An **image manifest** is a JSON document that lists the config and the ordered layers, each as a *descriptor* with `mediaType`, `digest` and `size`.
- An **image index** is a JSON document that lists several manifests, one per platform (for example `linux/amd64` and `linux/arm64`). This is how one tag serves several CPU architectures (C12-L05).
- An **image layout** is a directory format: a file `oci-layout`, an `index.json` entry point and a `blobs/sha256/` directory holding every JSON document and layer under the file name of its digest. Because every object is named by its own hash, anything can be verified by re-hashing it.

**Runtime specification.** Defines a **bundle**: a directory with a root filesystem and a file `config.json` that says everything the runtime needs: the process to run (`process.args`, `env`, `cwd`, `user`), the root path, mounts, and a `linux` section with the namespaces to create, cgroup resources and capabilities. Any compliant runtime (runc, crun, gVisor's runsc, Kata) can start a container from the same bundle. `config.json` is the machine-readable form of the recipe you followed by hand in C12-L02.

**Distribution specification.** Defines the HTTP API a **registry** offers: `GET /v2/<name>/manifests/<reference>` returns a manifest (the reference is a tag or a digest), `GET /v2/<name>/blobs/<digest>` returns a blob, plus uploads and tag listing. Docker Hub, GitHub Container Registry, Harbor, Amazon ECR and others implement it, so any client that speaks it can pull from any of them.

Together: the **image spec** says what you ship, the **distribution spec** says how you move it, and the **runtime spec** says how it is started. That is why an image built by Docker can be pushed to any registry and run by containerd, CRI-O, Podman or Kubernetes.

### 4.5 Other engines and runtimes at a glance

| Name | What it is |
|---|---|
| **crun** | An OCI runtime written in C; an alternative to runc, often the default in Podman on Fedora and RHEL. |
| **gVisor (runsc)** | An OCI runtime that interposes a user-space kernel between the application and the host kernel, for stronger isolation at some performance cost. |
| **Kata Containers** | An OCI-compatible runtime that starts each container or pod inside a lightweight VM. |
| **Podman** | A daemonless container engine with a Docker-compatible CLI; runs rootless by default (C12-L19). |
| **CRI-O** | A container runtime built only for Kubernetes; implements the Container Runtime Interface and uses runc or crun. |
| **nerdctl** | A Docker-compatible command line for containerd. |
| **containerd** | Used by Docker, by most Kubernetes distributions and by managed cloud Kubernetes services. |

### 4.6 What dockershim was, and what its removal changed

Kubernetes talks to a container runtime through the **Container Runtime Interface (CRI)**, a gRPC API. Early Kubernetes did not speak to Docker directly; a built-in adapter in the kubelet called **dockershim** translated CRI calls into Docker Engine calls. Docker itself did not implement CRI. Maintaining dockershim was a burden, because Docker in turn used containerd, so Kubernetes could simply talk to containerd directly. Dockershim was deprecated in Kubernetes 1.20 and **removed in 1.24 (May 2022)**.

What this changed:

- Nodes must run a CRI runtime: **containerd** or **CRI-O**. (Mirantis maintains `cri-dockerd`, an adapter, for the few sites that must keep Docker Engine on nodes.)
- Docker is no longer on the node, so `docker ps` on a node shows nothing. Use `crictl` (a CRI client) there.
- Workloads that relied on the node's Docker socket, such as image builds inside a pod through `/var/run/docker.sock`, stop working and need another approach (for example builds in CI, or BuildKit).

What it did **not** change: **images**. Docker builds OCI-format images, and containerd and CRI-O run them unchanged. Developers continue to build with Docker and deploy to Kubernetes exactly as before. The answer to the worried engineer is that the images will keep running.

### 4.7 Rootful and rootless daemons: a preview

By default dockerd runs as root, which is why the socket is powerful. **Rootless mode** runs the daemon and containers as an ordinary user, with a socket under the user's runtime directory (`$XDG_RUNTIME_DIR/docker.sock`) and user namespaces mapping container root to an unprivileged ID. It reduces the damage of an escape but has limitations (for example around low ports and some network features). Podman is rootless by design. C12-L19 covers both.

## 5. Architecture and working principles

### 5.1 From `docker run` to a running process

Figure 1 follows one `docker run` through the stack.

```mermaid
%% C12-D04 From docker run to a running process
%% Used in: C12-L03. Alt text: A sequence diagram of one docker run command. The CLI calls the dockerd API over a Unix socket, dockerd asks containerd to create and start a container, containerd starts a shim, the shim calls runc, runc sets up namespaces and cgroups and starts the application process, then runc exits and the shim stays as the parent.
sequenceDiagram
    participant CLI as docker CLI
    participant D as dockerd
    participant C as containerd
    participant S as containerd-shim-runc-v2
    participant R as runc
    participant P as Application process
    CLI->>D: POST /containers/create then /start (docker.sock)
    D->>D: prepare image, network, volumes, config
    D->>C: create task for container (gRPC)
    C->>S: start shim for this container
    S->>R: runc create with OCI bundle (config.json)
    R->>P: set up namespaces, cgroups, rootfs; exec entrypoint
    R-->>S: exit (container keeps running)
    S-->>C: task started, pid
    C-->>D: running
    D-->>CLI: container ID
    Note over S,P: shim stays as parent, holds stdio, reports exit code
```

*Figure 1. From docker run to a running process.*

How to read it:

1. The CLI sends `POST /containers/create` and then `POST /containers/{id}/start` to dockerd through the Unix socket. (If the image is missing, the CLI first asks dockerd to pull it, which uses the distribution API.)
2. dockerd prepares what is Docker-specific: it resolves the image, creates the network endpoint and volumes, and assembles the container configuration.
3. dockerd asks containerd, over gRPC, to create a container and a task. containerd prepares the root filesystem as an overlay snapshot of the image layers.
4. containerd starts a **shim** process for this container.
5. The shim runs **runc** with an OCI bundle (the root filesystem and `config.json`).
6. runc creates the namespaces and the cgroup, sets up the root with `pivot_root`, drops capabilities, applies seccomp, and executes the image's entrypoint. This is your hand-made recipe, automated.
7. runc **exits**. The application keeps running and the shim becomes its parent, holding the output streams and waiting for the exit code.
8. The result travels back up and `docker run` prints the container ID (or, in attached mode, starts streaming the output).

**Alt text:** Sequence from the docker CLI through dockerd, containerd, the shim and runc down to the application process, ending with runc exiting and the shim staying as parent.

### 5.2 Where things live on the host

| Thing | Typical location on Ubuntu with Docker Engine |
|---|---|
| Docker API socket | `/var/run/docker.sock` (`/run/docker.sock`) |
| containerd socket | `/run/containerd/containerd.sock` |
| Docker data (images with the classic store, volumes, container metadata) | `/var/lib/docker` |
| containerd data (images with the containerd store, snapshots) | `/var/lib/containerd` |
| containerd namespace used by Docker | `moby` |
| runc state directory for Docker | `/run/docker/runtime-runc/moby` |
| OCI bundle of a running container | `/run/containerd/io.containerd.runtime.v2.task/moby/<container-id>/` |
| Container's cgroup (systemd driver) | under `/sys/fs/cgroup/system.slice/docker-<container-id>.scope` |

Paths can differ between releases and between packaging choices. The point is that each layer keeps its own records, and the **container ID** is the thread that ties them together: the same 64-hex-character ID appears in `docker ps`, the API, `ctr`, the shim's command line, `runc list`, the bundle path and the cgroup name. Following that ID is the method for finding a container at each layer.

### 5.3 Why the layering exists

Splitting the system this way gave each layer one job and a standard interface. runc follows the OCI runtime spec, so it can be replaced by crun or gVisor without changing containerd. containerd offers a stable gRPC API, so Kubernetes can use it without Docker's higher-level features. dockerd keeps what is specific to Docker (build, Compose, networks, the developer-friendly API). This is why the dockershim removal was possible without breaking images: the lower half of the stack was already shared.

### 5.4 A container is a process: the proof from this layer

Everything in this lesson ends in one kernel object. The `State.Pid` that Docker reports, the PID in `ctr tasks list`, the PID in `runc state` and the process that is the shim's child are all the same host PID. If those four numbers disagree, you are looking at different containers. The lab asks you to prove they match.

## 6. Real-world engineering examples

These are illustrative scenarios.

**"Docker is deprecated" in a design meeting.** A manager asks whether the team must rewrite its Dockerfiles because the platform runs Kubernetes with containerd. You answer from this lesson: the Dockerfile and image format are OCI standards, `docker build` still produces what containerd runs, and only the node's runtime changed.

**A CI agent that cannot find its containers.** A pipeline job inside a Kubernetes pod runs `docker ps` and gets "cannot connect to the Docker daemon". The node uses containerd, no Docker socket exists, and mounting one would give the job root on the node. The team switches to a rootless BuildKit builder or a build service.

**A container survives a daemon restart.** During patching an administrator restarts dockerd. With live restore enabled the containers keep running, because their parent is the shim, not dockerd. Without it, containers are stopped when the daemon stops. Knowing the shim's role explains the setting.

**Debugging below Docker.** On a node, `docker ps` hangs because dockerd is overloaded. The engineer uses `ctr -n moby tasks list` and `runc list` to confirm the containers are still running, then restarts the daemon with confidence.

**Choosing a stronger runtime.** For a multi-tenant build service that runs customer code, a platform team asks whether containers are enough. Because the runtime spec is standard, they evaluate gVisor or Kata as a drop-in OCI runtime for those workloads only.

## 7. Technical demonstration

All commands are for **Ubuntu 24.04 with Docker Engine** (C12-L01). Commands that touch the sockets or `/run` need `sudo` unless your user is in the `docker` group; `ctr` and `runc` always need `sudo`. Install `jq` first: `sudo apt-get install -y jq`. Output is typical; IDs, versions and paths vary.

### 7.1 Which stack do I have?

```bash
docker version
docker info | grep -E 'Storage Driver|driver-type|Cgroup Driver|Cgroup Version|Runtimes|Default Runtime'
```

```text
Client: ...
Server: Docker Engine - Community
 Engine:
  Version:          <version>
 containerd:
  Version:          <containerd version>
 runc:
  Version:          <runc version>
 docker-init:
  Version:          <tini version>
 Storage Driver: overlay2            (or: overlayfs with driver-type: io.containerd.snapshotter.v1)
 Cgroup Driver: systemd
 Cgroup Version: 2
 Runtimes: io.containerd.runc.v2 runc
 Default Runtime: runc
```

`docker version` lists the components of the server side: the engine, containerd, runc and `docker-init` (the small init program used by `--init`, C12-L04). Record these versions in your notes. If the storage driver says `overlayfs` with a `driver-type` line, your Docker uses the containerd image store.

### 7.2 Talk to the daemon without the CLI

Start a container to inspect, then call the API with `curl`:

```bash
docker run -d --name c12-demo -p 8081:80 nginx
sudo curl -s --unix-socket /var/run/docker.sock http://localhost/version | jq '{Version, ApiVersion}'
sudo curl -s --unix-socket /var/run/docker.sock http://localhost/containers/json \
  | jq -r '.[] | [.Id[0:12], .Image, .State, .Names[0]] | @tsv'
```

```text
{ "Version": "<engine version>", "ApiVersion": "<api version>" }
<12 hex>    nginx    running    /c12-demo
```

- `--unix-socket PATH` makes curl connect to a socket file; the host part of the URL (`localhost`) is ignored but must be present.
- The API path `/containers/json` is what `docker ps` calls.

Save the full ID for the next steps:

```bash
ID=$(docker inspect --format '{{.Id}}' c12-demo)
echo "$ID"
HOSTPID=$(docker inspect --format '{{.State.Pid}}' c12-demo)
echo "docker says the main process has host PID $HOSTPID"
```

### 7.3 Find it in containerd

```bash
sudo ctr namespaces list
sudo ctr -n moby containers list
sudo ctr -n moby tasks list
```

```text
NAME
moby
CONTAINER       IMAGE    RUNTIME
<64 hex ID>     -        io.containerd.runc.v2
TASK            PID      STATUS
<64 hex ID>     <PID>    RUNNING
```

`ctr` is containerd's own debugging client (do not use it for daily work). Docker keeps its containers in a containerd **namespace** called `moby`; this is a containerd namespace for organising objects, unrelated to Linux namespaces. The IMAGE column can be empty for Docker-created containers. The PID in `tasks list` must equal `$HOSTPID`.

### 7.4 Find the shim

```bash
ps -ef | grep "[c]ontainerd-shim" | grep "$ID"
```

```text
root  <pid>  1  ...  /usr/bin/containerd-shim-runc-v2 -namespace moby -id <64 hex ID> -address /run/containerd/containerd.sock
```

The shim's command line carries the namespace and the container ID. Its parent is PID 1 (systemd), not dockerd: that is why the container survives a dockerd restart when live restore is on. Its child is the container's main process:

```bash
ps -o pid,ppid,comm --ppid "$(pgrep -f "containerd-shim.*$ID" | head -n 1)"
```

### 7.5 Find it in runc and read the OCI bundle

```bash
sudo runc --root /run/docker/runtime-runc/moby list
sudo runc --root /run/docker/runtime-runc/moby state "$ID" | jq '{id, pid, status, bundle}'
```

```text
ID          PID    STATUS    BUNDLE                                                        CREATED   OWNER
<64 hex>    <PID>  running   /run/containerd/io.containerd.runtime.v2.task/moby/<64 hex>   ...       root
```

The PID must again equal `$HOSTPID`. `--root` tells runc where its state lives; Docker uses its own directory, so plain `runc list` shows nothing. Now read the bundle's `config.json`, the runtime specification's description of the container:

```bash
BUNDLE=$(sudo runc --root /run/docker/runtime-runc/moby state "$ID" | jq -r .bundle)
sudo jq '.process.args' "$BUNDLE/config.json"
sudo jq '[.linux.namespaces[].type]' "$BUNDLE/config.json"
sudo jq '.linux.cgroupsPath, .linux.resources' "$BUNDLE/config.json"
sudo jq '.process.capabilities.bounding' "$BUNDLE/config.json"
```

```text
[ "nginx", "-g", "daemon off;" ]            (the image's command; may be wrapped by an entrypoint script)
[ "mount", "network", "pid", "ipc", "uts" ] (plus "cgroup" on many cgroup v2 hosts)
"system.slice:docker:<64 hex>"               (or "/docker/<id>" with the cgroupfs driver)
{ ... }                                      (resource limits; empty values mean unlimited)
[ "CAP_CHOWN", "CAP_DAC_OVERRIDE", ... ]     (the reduced capability set)
```

This is the file runc reads. The names are the OCI ones (`mount`, `network`), not the shorter Linux names (`mnt`, `net`). You can match it to your hand-made container: the namespace list, the cgroup, and the capability set are all there. The process arguments come from the image configuration; C12-L07 explains `ENTRYPOINT` and `CMD`.

### 7.6 The same process from the kernel's view

```bash
sudo ls -l /proc/$HOSTPID/ns | awk '{print $9, $10, $11}'
sudo readlink /proc/1/ns/net /proc/$HOSTPID/ns/net
cat /proc/$HOSTPID/cgroup
```

The `net` links of PID 1 and the container differ (a separate network namespace); the container's `cgroup` file shows the scope under which dockerd, via runc, placed it. Four tools, one process.

### 7.7 Export an image and read it as OCI

```bash
docker pull alpine
mkdir -p ~/c12-oci && docker save alpine -o ~/c12-oci/alpine.tar
cd ~/c12-oci && mkdir -p alpine && tar -xf alpine.tar -C alpine
ls alpine
jq . alpine/index.json
```

```text
blobs  index.json  manifest.json  oci-layout  repositories       (names vary by Docker version)
{ "schemaVersion": 2, "manifests": [ { "mediaType": "application/vnd.oci.image.manifest.v1+json",
  "digest": "sha256:<64 hex>", "size": <bytes>, ... } ] }
```

Older Docker versions write only `manifest.json`; newer ones write an OCI layout with `index.json` and `blobs/`. With the containerd image store, `index.json` may point to an image *index* with several platform manifests, some of whose blobs are not present locally. Follow the chain by hand once:

```bash
D=$(jq -r '.manifests[0].digest' alpine/index.json | cut -d: -f2)
jq . "alpine/blobs/sha256/$D"
sha256sum "alpine/blobs/sha256/$D"
```

The `sha256sum` output starts with the same hex string as the file's name: **content addressing**. The manifest names a config blob and layer blobs the same way, and the lab's `oci_inspect.py` walks and verifies the whole chain, including image indexes.

### 7.8 The distribution API

```bash
curl -sI https://registry-1.docker.io/v2/ | head -n 4
TOKEN=$(curl -s "https://auth.docker.io/token?service=registry.docker.io&scope=repository:library/alpine:pull" | jq -r .token)
curl -s -H "Authorization: Bearer $TOKEN" \
  -H "Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json" \
  https://registry-1.docker.io/v2/library/alpine/manifests/latest | jq '.mediaType'
```

```text
HTTP/2 401
...www-authenticate: Bearer realm="https://auth.docker.io/token",service="registry.docker.io"
"application/vnd.oci.image.index.v1+json"      (or the Docker manifest list media type)
```

The `/v2/` endpoint answers 401 and tells the client where to get a token; the second request retrieves the manifest by tag, exactly what `docker pull` does first. Fetching a manifest by tag counts toward Docker Hub's pull limits, so do not loop it (C12-L05).

Remove the demo container when you are done: `docker rm -f c12-demo`.

## 8. Hands-on lab

**C12-LAB03: Follow a container down the stack** (tier: local-vm, free, about 60 to 75 minutes). Full instructions: `labs/LAB03_Follow_A_Container_Down_The_Stack/README.md`.

Summary: in **Part A** (offline, needs only Python 3) you generate a small OCI image layout, walk it from `index.json` to the layers with `oci_inspect.py`, and re-hash every blob. In **Part B** (needs Docker Engine and `sudo`) you start `c12-lab03-web`, find it through the API socket, containerd, the shim and runc, read its `config.json`, export an image with `docker save` and inspect it with the same tool. You record the result in `trace.txt`. `check.sh` recomputes Part A itself and, if Docker is available, compares your Part B IDs and PIDs with the live system.

Quick start (Bash):

```bash
cd labs/LAB03_Follow_A_Container_Down_The_Stack
bash setup.sh        # creates ~/c12-lab03 with the sample OCI layout and a trace.txt template
python3 files/oci_inspect.py ~/c12-lab03/sample      # Part A
# Part B: follow README steps with Docker, fill ~/c12-lab03/trace.txt
bash check.sh        # PASS/FAIL (and SKIP lines for Part B if Docker is not usable)
bash cleanup.sh
```

**Honest status:** Part A was run and verified by the author (the OCI layout generator and inspector, with a tamper test). Part B depends on a live Docker Engine, containerd and runc and was syntax-checked only; it has **not** been run against real containers by the author. Set `REQUIRE_DOCKER=1` to make `check.sh` fail instead of skipping Part B.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ctr containers list` is empty | You queried the `default` containerd namespace | Use `-n moby` for Docker's containers (or `-n k8s.io` on Kubernetes nodes) |
| `runc list` is empty | Docker keeps runc's state in its own root directory | Add `--root /run/docker/runtime-runc/moby` |
| `permission denied` on `ctr`, `runc` or `/run/...` | These tools and paths are root-only | Use `sudo` |
| `curl: (7) Couldn't connect to server` with `--unix-socket` | Wrong socket path, or the daemon is not running | `ls -l /var/run/docker.sock`; `systemctl status docker` |
| `curl` to the socket says `permission denied` | Your user cannot write to the socket | `sudo curl ...` or use the `docker` group |
| The PIDs from different tools disagree | Different containers, or the container restarted between commands | Compare by full container ID; re-read all PIDs in one go |
| `docker save` output has no `index.json` | An older Docker writes only `manifest.json` | Use the legacy `manifest.json` chain, or update Docker; `oci_inspect.py` reports what it finds |
| A blob listed in the index is missing from the saved tar | The containerd image store exports only the platform you pulled | Normal: the tool prints `blob not present`; inspect the platform you have |
| Digest check fails in `oci_inspect.py` | The file was edited, truncated or compressed again | Re-extract the tar; never edit blobs |
| "Docker is deprecated, our images will break" | Confusing the dockershim removal with image compatibility | Images are OCI images and run on containerd and CRI-O unchanged |

**Debugging method.** Start from the *symptom's layer*. If `docker` commands fail, check the client, the socket and `systemctl status docker`. If `docker` is slow or hung but containers run, check them below it with `ctr` and `runc`. If a container will not start, read `docker logs`, then look at the runc error that dockerd reports (it usually names the failing step: mount, namespace, cgroup). Always use the full container ID as the key across layers.

## 10. Best practices

- **Keep the layers straight** when you diagnose: CLI and API, dockerd, containerd and shim, runc, kernel.
- **Treat `docker.sock` as root.** Do not mount it into containers unless you accept that the container controls the host's Docker; prefer rootless builders or a dedicated build service.
- **Use contexts** to reach remote daemons instead of editing environment variables, and over SSH rather than an unauthenticated TCP port.
- **Prefer standards in your tooling.** Build OCI images, push to registries through the distribution API, and avoid features that only one engine understands when you need portability.
- **Pin by digest when you need exactness**; digests are content hashes, so they verify what you pull (C12-L05).
- **Use `ctr` and `runc` only for inspection.** Changing containers behind Docker's back leaves Docker's records wrong.
- **Know your versions.** Record `docker version` (engine, containerd, runc) in runbooks; Kubernetes nodes need containerd 2.x or CRI-O going forward.
- **Enable live restore** on hosts where daemon restarts must not stop containers, and test it.

## 11. Knowledge check

Answers are in `exercises/L03_answers.md`.

1. **(Multiple choice)** Which component creates the namespaces and cgroups for a container and then exits?
   a) dockerd  b) containerd  c) runc  d) the shim

2. **(Multiple choice)** The OCI distribution specification defines:
   a) the layout of a container's root filesystem  b) the HTTP API of a registry  c) the format of `config.json`  d) the Kubernetes CRI

3. **(Conceptual)** List, in order, the components a `docker run nginx` passes through, and state one job of each.

4. **(Conceptual)** Describe the image, runtime and distribution specifications in one sentence each, and explain how together they make an image built by Docker runnable by containerd or CRI-O.

5. **(Scenario)** On a Kubernetes node you run `docker ps` and see nothing, yet pods are running. Explain why and name the tools you would use instead.

6. **(Scenario)** An administrator restarts dockerd for a patch. Under what condition do the running containers survive, and which component makes that possible?

7. **(Practical)** Write the commands that (a) get the host PID of container `web` from Docker, (b) get it from containerd, and (c) get it from runc, so you can confirm all three agree.

8. **(Conceptual)** A layer blob's file name is `sha256:<hex>`. If one byte inside the blob changes, what happens to its digest, to the manifest that lists it, and to a tag that points at that manifest?

9. **(Scenario)** A manager says "Kubernetes dropped Docker, so we must rewrite our Dockerfiles and rebuild everything." Give a three-sentence answer and one thing that genuinely does need to change.

## 12. Practical assignment

**Scenario.** Brewbase will run on a platform whose nodes use containerd and no Docker. The platform team asks you to show that you understand the stack and that the existing images will work.

**Requirements.**

1. Complete **C12-LAB03** Part A: `trace.txt` contains the digests and counts of the sample OCI layout (index digest, manifest digest, config digest, layer count) matching the checker's own computation.
2. Part B (if you have Docker): `trace.txt` contains the full container ID and the PIDs from Docker, containerd, runc and the shim's child, all equal, plus the bundle path and the number of namespaces in `config.json`.
3. `trace.txt` also names the OCI `mediaType` of the manifest in a `docker save` export and whether your Docker uses the classic or the containerd image store.
4. A file `note.md` (120 to 200 words) answers the platform team: will the Docker-built images run on containerd, what does the OCI standard guarantee, and what changes for a pipeline that mounts `/var/run/docker.sock`.
5. `bash check.sh` prints PASS for every check it runs; Part B checks may be SKIP only if Docker is unavailable.

Acceptance: all checks pass, and `note.md` correctly separates image compatibility (unchanged) from node tooling (changed). Hints: `exercises/L03_hints.md`. Reference solution: `exercises/L03_solution.md`.

## 13. Lesson summary

- `docker` is a client; dockerd is the server, reached through `/var/run/docker.sock`. Whoever can use the socket has root-level control.
- Below dockerd: containerd (image and container manager), a shim per container (parent, holds stdio, reports exit) and runc (creates namespaces and cgroups, then exits). The container ID ties all layers together.
- The OCI standards: the image spec (layers, config, manifest, index, layout, all content-addressed by SHA-256), the runtime spec (a bundle with `config.json`) and the distribution spec (the registry HTTP API). They make images portable across engines and registries.
- `ctr -n moby` and `runc --root /run/docker/runtime-runc/moby` let you see containers below Docker. Their PIDs match `docker inspect`.
- Docker can store images in the classic overlay2 driver or in the containerd image store; both use overlayfs and OCI images.
- Kubernetes removed dockershim in 1.24; nodes use containerd or CRI-O. Images built by Docker are OCI images and still run. What changed is the node's tooling and anything that depended on the Docker socket.
- Other runtimes (crun, gVisor, Kata) and engines (Podman, CRI-O, nerdctl) plug into the same standards.

**Next:** C12-L04 returns to daily use: the container lifecycle, signals and PID 1, and the `docker` CLI commands that inspect and clean up.

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the architecture overview and Engine API reference. https://docs.docker.com/
- **NIST SP 800-190: Application Container Security Guide** (NIST): describes the container stack and its risks. https://csrc.nist.gov/pubs/sp/800/190/final
- **Containers From Scratch** (Liz Rice, GOTO 2018): a talk that connects the stack to the kernel features. https://www.youtube.com/watch?v=8fi7uSYlOdc
- **iximiuz Labs** (Ivan Velichko): playgrounds on containerd, runc and OCI images, with a free tier. https://labs.iximiuz.com/
