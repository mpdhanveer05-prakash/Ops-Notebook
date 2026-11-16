---
id: C12-L01
course: C12
module: C12-M1
title: The packaging problem and your first containers
level: beginner
type: mixed
estimated_minutes: 90
prerequisites: [C02-L09, C02-L10, C04-L11]
environment: local-vm
cost: "Free. Docker Engine is free software; a free Ubuntu 24.04 VM, WSL2 or native install is enough."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 and Buildx plugins", "curl"]
diagrams: [C12-D01]
labs: [C12-LAB01]
deprecations: [DEP-54]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# The packaging problem and your first containers

## 1. Lesson introduction

Brewbase has two APIs. The `orders-api` is written in Node.js and the `inventory-api` is written in .NET. A new developer, Asha, joins the team on Monday. By Wednesday she has the Node.js API running on her laptop, but it refuses to start on the staging server: staging has an older Node.js release installed because another application on the same server needs it. Meanwhile the .NET API runs on staging but needs a runtime that Asha's laptop does not have. Everyone says the same sentence: "But it works on my machine."

Nothing is wrong with the code. The problem is that an application is never only its code. It also needs a particular language runtime, particular system libraries, particular configuration and a particular operating system layout. When those differ from one place to another, the same code behaves differently. For years teams answered this with long installation documents, shared servers that nobody dared touch, or one virtual machine per application. Each answer works, and each costs time, money or both.

A **container** is a different answer. It packages an application together with everything it needs except the operating system kernel, and runs it as an isolated process on a normal Linux host. In this lesson you will see why that idea appeared, compare it honestly with virtual machines, install Docker Engine on Ubuntu 24.04, and run, inspect, stop and remove your first containers. You will also see the container's process from the host side, which is the first clue that a container is not a small computer. Lesson C12-L02 builds on that clue.

**The problem this lesson solves:** the same application behaves differently on different machines, servers become unrepeatable, and giving every application its own virtual machine wastes capacity. Containers give you a repeatable package that starts in the time it takes to start a process.

## 2. Prerequisites

- C02-L09 and C02-L10: installing packages with apt, and processes and signals on Linux (`ps`, `kill`).
- C04-L11: what a TCP port is, and the idea that a service listens on an address and port.
- A Linux command line on Ubuntu 24.04 where you can use `sudo`. A VM, WSL2 or a spare machine all work. Do not use a machine that holds data you cannot lose, because you will install software and change group membership.

**Self-check:**

1. Which command shows every process on a Linux system with its parent? (`ps -ef`, or `ps -ef --forest` for a tree.)
2. What does it mean when a server "listens on port 80"? (A process has asked the kernel for incoming connections to that port on one or more addresses.)
3. Which user may bind a port below 1024 on Linux without extra capabilities? (root.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the dependency, drift and density problems that containers solve compared with installing applications directly on hosts or VMs.
2. Compare containers and virtual machines in terms of kernel sharing, isolation boundary, start-up time and resource overhead.
3. Install Docker Engine with the Compose and Buildx plugins on Ubuntu 24.04 and verify the installation.
4. Run, list, stop and remove containers and identify the container process from the host with `ps`.

## 4. Conceptual explanation

### 4.1 Three problems with installing applications directly

Suppose you install every application straight onto a shared Linux server. Three problems appear sooner or later.

**Dependency conflicts.** Application A needs library version 1 and application B needs version 2, but a server normally holds one version of a system library or language runtime. Package managers can sometimes install both side by side. Often they cannot, or the effort is high enough that people give up and buy another server.

**Configuration drift.** Over months, people log in and change things: a package is upgraded to fix an urgent bug, a configuration file is edited by hand, a cron job is added. The server slowly becomes different from its twin, and nobody has a complete record of how. A server like this is called a **snowflake server**: unique, fragile and impossible to recreate exactly. The staging server in Asha's story is a snowflake. When it fails, no one can rebuild it with confidence.

**Low density, or the opposite.** If you refuse to share a server between applications to avoid the first two problems, you end up with many lightly loaded machines. If you share them, you get conflicts. Neither is efficient. Density means how many workloads you get out of one physical or virtual machine.

The ideal is: *package once, run the same package anywhere, and run many packages on one host without them affecting each other.*

### 4.2 Virtual machines: one answer, with a price

A **virtual machine (VM)** emulates a whole computer. A program called a **hypervisor** sits between the hardware and the VMs and gives each VM virtual CPUs, memory, disks and network cards. Inside each VM runs a complete operating system, including its own **kernel**: the core of the operating system that manages memory, processes and devices.

VMs solve the three problems well. Each application gets its own operating system, so there are no dependency conflicts, and a VM image can be rebuilt from a recipe, which fights drift. The isolation boundary is strong, because two VMs share only the hypervisor and the hardware. The price is weight: every VM boots a full operating system, holds a copy of it in memory and on disk, and takes noticeable time to start. If an API needs 200 MB of memory for its own work, its VM also pays for the guest operating system.

### 4.3 Containers: share the kernel, isolate the rest

A container takes a different route. It does not emulate hardware and does not boot a second operating system. Instead the host's single kernel runs the application as an ordinary process, and kernel features restrict what that process can see and use. The container carries its own copy of the *files* the application needs (language runtime, libraries, configuration), but not its own kernel.

Figure 1 shows the two models side by side.

```mermaid
%% C12-D01 Containers vs virtual machines on one host
%% Used in: C12-L01. Alt text: Two stacks drawn side by side. On the left a virtual machine host has hardware, a hypervisor and two virtual machines that each carry their own guest kernel, libraries and application. On the right a container host has hardware, one shared host kernel, a container runtime and two containers that each carry only libraries and an application.
flowchart TB
    subgraph VMH["Virtual machine host"]
        direction TB
        HW1["Hardware"] --> HV["Hypervisor"]
        HV --> VM1["VM 1: guest kernel + libraries + orders-api"]
        HV --> VM2["VM 2: guest kernel + libraries + inventory-api"]
    end
    subgraph CH["Container host"]
        direction TB
        HW2["Hardware"] --> K["One shared host kernel"]
        K --> RT["Container runtime"]
        RT --> C1["Container 1: libraries + orders-api"]
        RT --> C2["Container 2: libraries + inventory-api"]
    end
    classDef kernel fill:#fde68a,stroke:#92400e,color:#1c1917
    class K,VM1,VM2 kernel
```

*Figure 1. Containers vs virtual machines on one host.*

How to read it:

1. On the left, the hypervisor splits the hardware into virtual machines. Each VM contains a guest kernel plus its own libraries and application.
2. On the right, there is exactly one kernel for the whole host. The container runtime asks that kernel to start each application as an isolated process.
3. Each container holds only the libraries and application files, so it is much smaller than a VM and starts like any process.
4. The highlighted boxes are the kernels. Containers run on *one* shared kernel; every VM runs *its own*.

**Alt text:** Two stacks side by side: VMs each carry a guest kernel above a hypervisor, while containers share one host kernel and carry only libraries and application.

### 4.4 Comparing the two honestly

| Property | Virtual machine | Container |
|---|---|---|
| What is isolated | A whole computer (virtual hardware) | A process and its view of files, network, processes |
| Kernel | One guest kernel per VM | The host's kernel, shared |
| Isolation boundary | Hypervisor, a small and narrow interface | Kernel features; the kernel is a much larger attack surface |
| Start-up | Boot an operating system | Start a process (typically a fraction of a second of runtime overhead; measure on your own host) |
| Resource overhead | A guest OS in memory and disk per VM | Little beyond the application and its files |
| Operating system inside | Anything the hypervisor supports (Linux, Windows, BSD) | Must match the host kernel type: Linux containers need a Linux kernel |
| Typical use | Strong separation, different operating systems, whole-server migration | Packaging and running services, many per host |

Two honest points follow from the table.

First, **a container is not a smaller VM and is not automatically a security boundary as strong as a VM**. Because all containers share one kernel, a flaw in that kernel can affect all of them. This is why later lessons (C12-L18) add non-root users, dropped capabilities and read-only filesystems, and why some platforms put each container inside a very small VM for hostile workloads.

Second, **containers and VMs work together**. In real systems containers usually run *on* VMs, which is why cloud providers sell VMs and why your lab machine is a VM. And on macOS or Windows there is no Linux kernel, so tools like Docker Desktop quietly run a small Linux VM and put the containers inside it.

### 4.5 Image, container, registry: first definitions

You will meet three words constantly. Short definitions now, precise ones in later lessons.

- An **image** is a read-only package: the files an application needs plus metadata such as the default command to run. An image is like a recipe frozen with all its ingredients. It does nothing by itself.
- A **container** is a running (or stopped) instance created from an image. You can start many containers from one image, as you can run one program many times.
- A **registry** is a server that stores and distributes images. Docker Hub is the best-known public registry. When you run `docker run nginx` and the image is not on your machine, Docker downloads it from a registry first.

The shortest summary: **you build or download an image, you run it as a container, and you share images through a registry.**

### 4.6 Twelve-factor ideas that make an application container-friendly

A container is easy to start and easy to throw away. Applications that fit this model follow a few habits from the "twelve-factor app" guidance. Three matter most on day one.

- **Configuration in the environment.** The application reads database addresses, passwords and feature flags from environment variables, not from files baked into the image. Then the same image runs in development and production with different settings.
- **Logs to standard output.** The application writes logs to `stdout` and `stderr` and does not manage log files. The container runtime collects them, and `docker logs` shows them.
- **Disposability.** The application starts fast and shuts down cleanly when asked, because containers are stopped and replaced often. Anything that must survive goes into a database or a volume, not into the container's own files.

The Brewbase services already follow these habits: every service reads its settings from the environment, logs JSON to stdout, and exposes `/healthz` so a platform can tell when it is ready.

## 5. Architecture and working principles

### 5.1 What you install: Docker Engine and its plugins

On Linux the usual way to run containers is **Docker Engine**. It is a set of programs:

- the **`docker` command** (the client) that you type;
- **`dockerd`**, a background service (the daemon) that receives requests from the client and does the work;
- **containerd and runc**, lower-level components that dockerd uses to start containers (explained in C12-L03);
- two plugins that this course uses constantly: **Buildx** (`docker buildx`, builds images) and **Compose v2** (`docker compose`, runs multi-container applications).

The client and daemon talk over a Unix socket, `/var/run/docker.sock`. Anyone who can write to that socket can ask the daemon to do anything the daemon can do, and the daemon runs as root.

### 5.2 The docker group and why it is root-equivalent

By default only root can use the socket. The installation instructions often suggest adding your user to the `docker` group so you can type `docker` without `sudo`. Convenient, but understand the trade: **membership of the `docker` group is equivalent to root access on that machine.** A member can start a container that mounts the host's root filesystem and edit any file, for example:

```bash
# Do NOT run this on a machine you do not own. It only shows why the group matters.
docker run --rm -v /:/host alpine cat /host/etc/shadow
```

That command would print the host's password hashes, because the container sees the host's `/` at `/host` and runs as root. So on shared or production hosts you add only administrators to the group. This course uses a throwaway VM, so the convenience is acceptable. C12-L19 shows rootless Podman, which avoids this risk by design.

### 5.3 Installing Docker Engine on Ubuntu 24.04

Use Docker's own apt repository, which provides current releases. Ubuntu also ships a package called `docker.io`, which is older and maintained by Ubuntu; do not mix the two. The steps below follow Docker's published instructions for Ubuntu; the exact lines change from time to time (newer pages use a `docker.sources` file instead of `docker.list`), so compare with the official installation page before you run them on a real machine.

```bash
# Ubuntu 24.04. Remove conflicting packages first (ignore "not installed" messages).
for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
  sudo apt-get remove -y "$pkg" 2>/dev/null || true
done

sudo apt-get update
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

What the important lines do:

- `signed-by=/etc/apt/keyrings/docker.asc` tells apt to trust packages from this repository only if they are signed by Docker's key, which you downloaded over HTTPS. This is the supply-chain protection for the install.
- `$(dpkg --print-architecture)` fills in `amd64` or `arm64`; `$VERSION_CODENAME` fills in `noble` on Ubuntu 24.04.
- The last line installs the engine, the client, containerd, and the Buildx and Compose plugins.

On Debian-family systems the service starts automatically. Check it, then add yourself to the group only if you accept the risk from section 5.2:

```bash
sudo systemctl status docker --no-pager
sudo usermod -aG docker "$USER"   # takes effect at next login
newgrp docker                      # or log out and in, to use the group in this shell
```

**WSL2 note.** On Ubuntu under WSL2 with systemd enabled (the default for recent Ubuntu images), the same steps work. Without systemd you must start the service by hand with `sudo service docker start`.

### 5.4 Desktop options

On a developer laptop you can instead install a desktop product that bundles an engine and a user interface:

| Option | Notes |
|---|---|
| Docker Desktop | Runs a Linux VM on macOS, Windows and Linux. Free for personal use, education and small businesses; **larger companies need a paid subscription**. Check the current licence terms before using it at work. |
| Rancher Desktop | Open-source desktop app; lets you choose the container engine. |
| Podman Desktop | Open-source interface for Podman, a daemonless engine (C12-L19). |
| Colima | Open-source Linux VM for macOS and Linux, started from a terminal. |

All of them give you the same `docker` or `podman` commands. This course targets Docker Engine on Ubuntu, so commands behave identically on a cloud VM, a CI runner and your lab VM.

### 5.5 What `docker run` does, in one paragraph

When you type `docker run nginx`, the client sends the request to dockerd. If the `nginx` image is not already stored locally, dockerd pulls it from a registry (Docker Hub by default). It then creates a container from the image: a writable layer on top of the read-only image, a private network, and a configuration. Finally it asks the lower layers to start the image's default command as an isolated process. C12-L03 follows each of those steps with real tools.

### 5.6 Where to practise without installing anything

An older recommendation was the "Play with Docker" website. **It was shut down on 1 March 2026**, so older tutorials that link to it will fail. Browser-based alternatives that exist today include iximiuz Labs (free tier) and Killercoda. A local VM is still the best way to learn, because you can see the host and the container side by side.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named company.

**Onboarding in minutes.** A small team keeps the Brewbase `orders-api` in a Git repository with a `Dockerfile`. A new developer installs Docker, runs two commands, and has the same Node.js runtime as everyone else. The onboarding page shrinks from four pages of version instructions to a paragraph.

**Two runtimes on one staging server.** The `inventory-api` needs one .NET runtime release and a legacy report tool needs another. Installed directly, these conflict. As containers, each ships its own runtime, and the server only needs Docker.

**Throwaway test dependencies.** A developer tests the Brewbase worker against PostgreSQL. Instead of installing a database system-wide, she runs a PostgreSQL container for the afternoon and removes it when finished. Her laptop stays clean.

**Where containers are the wrong first answer.** A team must run a Windows desktop application, or needs strong isolation for code written by untrusted customers. Linux containers cannot run a Windows program, and sharing a kernel with hostile code is a risk. A VM, or containers inside a VM, fits better.

## 7. Technical demonstration

All commands are for **Ubuntu 24.04 with Docker Engine** installed as in section 5.3. Lines starting with `$` are what you type; the text block after each command is typical output, which varies in IDs, times and sizes.

### 7.1 Verify the installation

```bash
docker --version
docker compose version
docker buildx version
docker version
```

Expected output (version numbers will differ on your machine):

```text
Docker version <major>.<minor>.<patch>, build <hash>
Docker Compose version v2.<minor>.<patch>
github.com/docker/buildx v0.<minor>.<patch> <hash>
Client: Docker Engine - Community
 Version: <your version>
 ...
Server: Docker Engine - Community
 Engine:
  Version: <your version>
```

If `docker version` prints the client section and then `permission denied while trying to connect to the Docker daemon socket`, you are not root and not in the `docker` group. Use `sudo docker ...` or fix the group membership.

### 7.2 The traditional first container

```bash
docker run hello-world
```

```text
Unable to find image 'hello-world:latest' locally
latest: Pulling from library/hello-world
...
Status: Downloaded newer image for hello-world:latest

Hello from Docker!
This message shows that your installation appears to be working correctly.
...
```

What happened: the image was not local, so it was pulled from Docker Hub (`library/hello-world`, the Docker Official Image); a container ran a tiny program that prints the message and exits. The container stopped because its one process ended. A container lives exactly as long as its main process.

### 7.3 A long-running service on a published port

```bash
docker run -d --name web1 -p 8080:80 nginx
```

```text
<64-hex-character container ID>
```

- `-d` (detached) runs the container in the background and prints its ID.
- `--name web1` gives it a name you can use instead of the ID. Names must be unique among existing containers.
- `-p 8080:80` **publishes** a port: connections to port 8080 on the host are forwarded to port 80 inside the container, where NGINX listens. The format is `host_port:container_port`.
- `nginx` is the image; with no tag, Docker uses the tag `latest`.

Test it:

```bash
curl -s http://localhost:8080 | head -n 4
```

```text
<!DOCTYPE html>
<html>
<head>
<title>Welcome to nginx!</title>
```

### 7.4 List, inspect the basics, stop, remove

```bash
docker ps            # running containers
docker ps -a         # all containers, including stopped ones
docker stop web1     # ask it to stop (SIGTERM, then SIGKILL after a grace period)
docker ps -a         # web1 is now "Exited"
docker rm web1       # delete the stopped container
docker rm -f web1 2>/dev/null || true               # force-remove by name if it is still around
```

A typical `docker ps` line has these columns: `CONTAINER ID`, `IMAGE`, `COMMAND`, `CREATED`, `STATUS`, `PORTS`, `NAMES`. The `PORTS` column for web1 reads like `0.0.0.0:8080->80/tcp` (and an IPv6 twin). `docker ps -a` after `hello-world` also shows an `Exited (0)` row: exit status 0 means success.

Notice the difference between *stop* and *remove*. A stopped container still exists with its files and log; `docker rm` deletes it. Forgetting `docker rm` is the reason an unused host accumulates "Exited" rows.

### 7.5 See the container's process from the host

Start the container again and look at the host's process tree:

```bash
docker run -d --name web1 -p 8080:80 nginx
ps -ef --forest | grep -B2 -A3 'nginx: master' | head -n 12
pstree -ap | grep -B1 -A3 nginx | head -n 8     # pstree is in the psmisc package
```

```text
root     <pid>     1 ...  /usr/bin/containerd-shim-runc-v2 -namespace moby -id <container ID> ...
root     <pid>  <pid> ...   \_ nginx: master process nginx -g daemon off;
101      <pid>  <pid> ...       \_ nginx: worker process
```

(In a recent Docker release you may see the shim's name or flags slightly differently.) Read the tree from the bottom up. NGINX's worker processes run as an unprivileged user inside the container. Their parent is the NGINX master process. The master's parent is a small helper, `containerd-shim-runc-v2`, which stays alive to watch the container. That master process is *the container's main process*; seen from inside the container it is PID 1, but the host sees it with an ordinary PID. You can prove it is a normal process:

```bash
PID=$(docker inspect --format '{{.State.Pid}}' web1)
echo "host PID of the container's main process: $PID"
ls -l /proc/$PID/exe        # points at the nginx binary file
cat /proc/$PID/cgroup       # shows the cgroup the kernel put it in
```

Everything a container is, the kernel knows about as a process with extra restrictions. If you kill that PID from the host, the container stops. C12-L02 builds such a process by hand.

## 8. Hands-on lab

**C12-LAB01: Install a container engine and run your first services** (tier: local-vm, free, about 45 to 60 minutes). Full instructions: `labs/LAB01_Install_A_Container_Engine_And_Run_Your_First_Services/README.md`.

Summary: install Docker Engine with the Compose and Buildx plugins on Ubuntu 24.04, run an NGINX container named `c12-lab01-web` on a published port, find its main process on the host, record the facts in an evidence file, then remove everything the lab created. `check.sh` validates the evidence file and, while the container is running, the live service.

Quick start (Bash on Ubuntu 24.04):

```bash
cd labs/LAB01_Install_A_Container_Engine_And_Run_Your_First_Services
bash setup.sh        # checks for docker, creates ~/c12-lab01 and an evidence.txt template
# install Docker if setup.sh says it is missing: bash files/install_docker_ubuntu.sh
# run the container and fill in ~/c12-lab01/evidence.txt (see the README)
bash check.sh        # PASS/FAIL lines; exits non-zero if anything fails
bash cleanup.sh      # removes only the containers this lab created
```

`solution.sh` performs the lab for you; use it after your own attempt. **Honest status:** this lab depends on installing software with `sudo` and pulling images from Docker Hub, so its scripts were syntax-checked and the evidence validator was tested offline, but they have not been run against a live Docker Engine by the author. See the lab's `lab.yaml`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `permission denied while trying to connect to the Docker daemon socket` | Your user is not in the `docker` group, or the group change has not taken effect | Use `sudo`, or run `newgrp docker` or log in again after `usermod -aG docker` |
| `Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?` | The service is stopped (common in WSL2 without systemd) | `sudo systemctl start docker`, or `sudo service docker start` |
| `Bind for 0.0.0.0:8080 failed: port is already allocated` | Another container or program already uses host port 8080 | Choose another host port (`-p 8081:80`) or stop the other program (`sudo ss -ltnp \| grep 8080`) |
| `The container name "/web1" is already in use` | A stopped container with that name still exists | `docker rm web1`, or pick a new name |
| `curl: (56) Recv failure: Connection reset by peer` right after start | The service inside is still starting | Wait a second and retry; check `docker logs web1` |
| `curl` works inside but not from another machine | A firewall blocks the host port, or the port was published on `127.0.0.1` only | Check `docker ps` PORTS column and the host firewall |
| `E: Unable to locate package docker-ce` | The Docker apt repository was not added or `apt-get update` was skipped | Re-check the `docker.list` line (architecture and codename) and run `sudo apt-get update` |
| Both `docker.io` and `docker-ce` installed | Packages from Ubuntu and from Docker were mixed | Remove the Ubuntu packages first (section 5.3) |
| `docker ps -a` shows many `Exited` rows | Stopped containers were never removed | `docker rm` them, or use `docker run --rm` for one-shot containers |
| Image pull is refused or slow | No internet access, a proxy, or a registry pull limit | Check connectivity; see C12-L05 and C12-L16 for pull limits |

**Debugging method.** Read the *first* error line, not the last. Ask: is the client talking to the daemon (`docker version` shows a Server section)? Is the daemon healthy (`systemctl status docker`)? Does the image exist locally (`docker image ls`)? Is the container running (`docker ps -a`) and what did it print (`docker logs <name>`)? That four-question sequence resolves most first-day problems and is expanded in C12-L06.

## 10. Best practices

- **Install from Docker's official repository** (or use a documented desktop product) and record `docker version` in your notes, so others can reproduce your environment.
- **Treat `docker` group membership as root.** Add only administrators; prefer rootless Podman where it fits.
- **Name your containers** and keep the names meaningful; `docker ps` becomes readable.
- **Use `--rm` for one-shot containers** so they do not pile up.
- **Never keep data inside a container's own filesystem** if you need it later; the next lessons show volumes.
- **Pin the image tag you test with** (for example `nginx:1.27` rather than relying on `latest`); C12-L05 explains why.
- **Check licence terms** for desktop products before using them for work.
- **Design for the container model:** configuration from environment variables, logs to stdout, fast and clean shutdown.
- **Do not use a container as a security boundary for untrusted code** without further isolation.

## 11. Knowledge check

Answers are in `exercises/L01_answers.md`.

1. **(Multiple choice)** What do all containers on one Linux host share?
   a) a guest operating system image  b) the host kernel  c) the same filesystem  d) one network card emulated by a hypervisor

2. **(Multiple choice)** What does `docker run -d --name web1 -p 8080:80 nginx` do with the ports?
   a) listens on 80 on the host and forwards to 8080 in the container  b) forwards host port 8080 to port 80 in the container  c) forwards host port 80 to port 8080 in the container  d) opens both ports in the host firewall permanently

3. **(Conceptual)** Explain dependency conflicts, configuration drift and low density, and say which of them virtual machines and containers each address.

4. **(Conceptual)** A container's main process ends. What happens to the container, and why does `hello-world` show `Exited (0)` in `docker ps -a`?

5. **(Scenario)** Your team must run a Windows desktop reporting tool and also a Linux API on the same physical server. Can Linux containers run both? Explain what you would use.

6. **(Scenario)** A colleague proposes adding all twelve developers to the `docker` group on a shared production host "so nobody needs sudo". Evaluate the proposal.

7. **(Scenario)** An application writes its log to `/var/log/app/app.log` inside the container and reads its database password from a file baked into the image. Which twelve-factor habits does it break, and what would you change?

8. **(Practical)** After `docker run -d --name web1 -p 8080:80 nginx`, which commands show (a) the container's host PID, (b) the process tree with the shim, and (c) that the container is a process in a cgroup? Write them.

9. **(Conceptual)** Why is a container usually described as a weaker isolation boundary than a virtual machine, yet widely used? Give one situation where you would add a VM around containers.

## 12. Practical assignment

**Scenario.** Asha needs the Brewbase team to agree on how to run services on staging, and she wants a proof that containers work on a clean Ubuntu 24.04 machine. Complete **C12-LAB01** and write a short recommendation.

**Requirements.**

1. Docker Engine, the Compose v2 plugin and the Buildx plugin are installed from Docker's repository (or a documented alternative), and the three version commands succeed.
2. A container named `c12-lab01-web` serves the NGINX welcome page at `http://localhost:8080` (or the port set in `LAB_PORT`).
3. `evidence.txt` records the versions, the HTTP status, the container's host PID, the process name of that PID, and the name of its parent process, all matching the live system.
4. `evidence.txt` contains a two to three sentence answer on why `docker` group membership is root-equivalent.
5. A file `recommendation.md` (120 to 200 words) says when Brewbase should use containers and when it should use VMs, naming one concrete Brewbase example for each and one risk of the container approach.
6. After `bash cleanup.sh`, no container whose name starts with `c12-lab01-` exists.

Acceptance: `bash check.sh` prints PASS for every check and `bash check.sh --cleaned` passes after cleanup. Hints: `exercises/L01_hints.md`. Reference solution: `exercises/L01_solution.md`.

## 13. Lesson summary

- Applications need more than code: runtimes, libraries and configuration. Differences between machines cause "works on my machine", drift and snowflake servers.
- A virtual machine emulates a computer and runs its own kernel: strong isolation, higher overhead. A container is an isolated process on the host's shared kernel: light and fast, with a weaker boundary.
- An image is a read-only package, a container is a running instance of it, and a registry stores and distributes images.
- Install Docker Engine from Docker's apt repository with the Buildx and Compose plugins. Membership of the `docker` group is equivalent to root.
- `docker run`, `ps`, `stop`, `rm` and `logs` are the daily commands; `-d`, `--name` and `-p host:container` shape a service. A container lives as long as its main process.
- From the host, a container's main process is an ordinary process whose parent is a containerd shim. Containers are VMs' neighbours, not their miniatures.
- Container-friendly applications read configuration from the environment, log to stdout and shut down cleanly.

**Next:** C12-L02 builds a container from nothing but kernel features (namespaces, cgroups and overlayfs), so the process you just saw stops being magic.

## 14. Further learning

All optional.

- **Docker: Get started guides and workshop** (Docker Inc.): the official hands-on path from a first container to a multi-service application. https://docs.docker.com/get-started/
- **Docker documentation** (Docker Inc.): the reference for installation, CLI and Engine behaviour; check it for current installation lines. https://docs.docker.com/
- **Containers From Scratch** (Liz Rice, GOTO 2018): a conference talk that previews what C12-L02 builds. https://www.youtube.com/watch?v=8fi7uSYlOdc
- **iximiuz Labs** (Ivan Velichko): browser-based playgrounds and challenges, with a free tier. https://labs.iximiuz.com/
