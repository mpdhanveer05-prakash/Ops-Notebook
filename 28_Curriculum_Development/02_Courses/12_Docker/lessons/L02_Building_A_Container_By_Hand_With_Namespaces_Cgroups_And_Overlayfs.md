---
id: C12-L02
course: C12
module: C12-M1
title: Building a container by hand with namespaces, cgroups and overlayfs
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C12-L01, C02-L10, C02-L14]
environment: local-vm
cost: "Free. An Ubuntu 24.04 VM with root access; no Docker needed for this lesson."
tools: ["Ubuntu Server 24.04 LTS VM (cgroup v2, root via sudo)", "util-linux (unshare, nsenter, lsns)", "iproute2 (ip)", "busybox-static"]
diagrams: [C12-D02, C12-D03]
labs: [C12-LAB02]
deprecations: [DEP-06]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Building a container by hand with namespaces, cgroups and overlayfs

## 1. Lesson introduction

The Brewbase `orders-api` container was killed at 3 a.m. and its status says `Exited (137)`. A teammate says "the container ran out of memory." Another says "no, Docker has no memory limit set." Both are guessing, because both treat the container as a sealed box. If you know what a container is made of, you can answer in one command.

In lesson C12-L01 you saw that a container's main process is an ordinary process on the host. This lesson takes the next step: you will build the container yourself. You will create a process with its own view of processes, hostname and network, limit its memory with the kernel's control groups, give it a root filesystem assembled from read-only and writable layers, and connect it to a virtual network. At the end you will have made something that behaves like a Docker container using nothing but programs that come with Linux.

The point is not that you will build containers this way at work. The point is that after this lesson `docker run` stops being magic. You will recognise every feature a container runtime uses, which makes later lessons on images, networking, security and troubleshooting much easier.

**The problem this lesson solves:** if a container is a black box, you cannot reason about its limits, its isolation or its failures. Building one by hand shows exactly which kernel features provide each property.

## 2. Prerequisites

- C12-L01: containers as isolated processes sharing the host kernel.
- C02-L10: processes and signals on Linux (`ps`, `kill`, parent and child).
- C02-L14: disks, partitions and filesystems, including what `mount` does.
- Comfort with `sudo` on a VM that you may break. **Run every command of this lesson only on a disposable Ubuntu 24.04 VM**: you will mount filesystems and change the network as root.

**Self-check:**

1. What is the process ID of the first process started by the kernel on a Linux system? (1; today usually `systemd`.)
2. What does `mount` do? (It attaches a filesystem to a directory in the file tree.)
3. What signal does the kernel send when a process is killed for using too much memory? (SIGKILL, signal 9; the shell reports exit status 137.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create isolated PID, mount, UTS, network and user namespaces with `unshare` and enter them with `nsenter`.
2. Limit a process's memory and CPU with cgroup v2 controllers and observe the kernel enforcing the limit.
3. Assemble a root filesystem from overlayfs lower, upper and work directories and explain copy-on-write.
4. Explain which kernel features a container runtime combines and why a container is "just a process".

## 4. Conceptual explanation

### 4.1 There is no "container" object in the kernel

Linux has no system call that means "create a container". A container is a *recipe*: take an ordinary process and apply several independent kernel features to it. Each feature controls one aspect.

| Question about the process | Kernel feature that answers it |
|---|---|
| What can it **see**? (other processes, network interfaces, hostname, mounts) | **Namespaces** |
| How much can it **use**? (memory, CPU, number of processes) | **Control groups (cgroups)** |
| Which **files** does it see as `/`? | A **mount namespace** plus an **overlay filesystem** as its root |
| What is it **allowed to do**, even as root? | **Capabilities** and **seccomp** filters (previewed here, used in C12-L18) |

A container runtime such as runc (C12-L03) applies all of these, then runs the application. If one is missing, you have a weaker container: with no cgroup limit, a container can use all the host's memory; with no network namespace, it shares the host's network.

### 4.2 Namespaces: changing what a process can see

A **namespace** wraps a global system resource so that processes inside it see their own private copy. Linux has these kinds, which you will meet in container tools:

| Namespace | Isolates | Visible effect inside |
|---|---|---|
| `pid` | process IDs | The first process is PID 1; processes outside are invisible |
| `mnt` | the mount table | Mounts made inside are not visible outside, and the root can be replaced |
| `uts` | hostname and domain name | A different `hostname` |
| `ipc` | System V and POSIX message queues, shared memory | Separate IPC objects |
| `net` | network devices, addresses, routes, firewall rules, ports | Its own interfaces and its own port 80 |
| `user` | user and group IDs | UID 0 inside can map to an unprivileged UID outside |
| `cgroup` | the view of the cgroup tree | A cgroup appears as the root |
| `time` | boot-time and monotonic clock offsets (Linux 5.6 and later) | Rarely used in containers |

Every process belongs to exactly one namespace of each kind. The kernel exposes this under `/proc/<pid>/ns/`, as links whose text is a type and an inode number:

```bash
ls -l /proc/self/ns
```

```text
lrwxrwxrwx ... cgroup -> 'cgroup:[<number>]'
lrwxrwxrwx ... ipc -> 'ipc:[<number>]'
lrwxrwxrwx ... mnt -> 'mnt:[<number>]'
lrwxrwxrwx ... net -> 'net:[<number>]'
lrwxrwxrwx ... pid -> 'pid:[<number>]'
...
```

Two processes are in the same namespace if the numbers are equal. That is the test you will use to prove isolation. `lsns` lists all the namespaces on the system with their processes.

Three tools matter for the lesson:

- **`unshare`** starts a program in new namespaces: `unshare --pid --fork --mount-proc bash`.
- **`nsenter`** starts a program inside the namespaces of an *existing* process: `nsenter --target <pid> --pid --mount`.
- **`lsns`** lists namespaces.

A detail that surprises everyone: with `--pid`, the new PID namespace applies to the *children* of `unshare`, not to `unshare` itself, so you must add `--fork` for the shell to become PID 1 of the new namespace. And a new PID namespace still shows the *host's* processes in `ps` until you mount a fresh `/proc` that matches the namespace, because `ps` reads `/proc`. `--mount-proc` does that.

### 4.3 Control groups: limiting what a process can use

A **control group (cgroup)** is a node in a tree. You put processes in a node and set limits on that node; the kernel accounts and enforces them for everything inside. Modern distributions use **cgroup v2**, the *unified hierarchy*: one tree mounted at `/sys/fs/cgroup`. (The older cgroup v1 used a separate tree per resource and is deprecated: Kubernetes put v1 support in maintenance mode in v1.31 and kubelet refuses to run on v1 by default from v1.35, so your hosts must run v2. Ubuntu 24.04 uses v2 by default.)

You control a cgroup with plain files:

| File | Meaning |
|---|---|
| `cgroup.procs` | PIDs in this cgroup; write a PID to move that process in |
| `cgroup.controllers` | controllers available here (memory, cpu, pids, io ...) |
| `cgroup.subtree_control` | controllers enabled for the children of this cgroup (`+memory +cpu`) |
| `memory.max` | hard memory limit in bytes, or `max` for none |
| `memory.swap.max` | swap limit; set `0` to forbid swap |
| `memory.events` | counters: `low`, `high`, `max`, `oom`, `oom_kill` |
| `cpu.max` | `<quota> <period>` in microseconds; `50000 100000` means half of one CPU |
| `pids.max` | maximum number of processes (a defence against fork bombs) |

When a cgroup reaches `memory.max` and the kernel cannot reclaim memory, the **OOM killer** kills a process in that cgroup and increments `oom_kill` in `memory.events`. The victim receives SIGKILL, which is why a container killed this way shows exit code 137 (128 + 9). Docker's `--memory` option simply writes `memory.max`. That is the answer to the 3 a.m. question: `docker inspect` shows `OOMKilled: true`, and `memory.events` shows the counter.

### 4.4 Overlay filesystems: layers and copy-on-write

Images are made of layers (C12-L05). At run time the layers must look like one ordinary directory tree. The kernel's **overlayfs** does this by stacking directories:

- **`lowerdir`**: one or more read-only directories (the image layers). Several can be given, separated by colons, with the leftmost on top.
- **`upperdir`**: one writable directory (the container's own changes).
- **`workdir`**: an empty scratch directory on the same filesystem as `upperdir`, required by overlayfs for atomic operations.
- **`merged`**: the mount point that shows the combined view.

```bash
mount -t overlay overlay -o lowerdir=lower,upperdir=upper,workdir=work merged
```

Rules for reading and writing, which Figure 1 summarises:

- **Read:** a file is taken from the highest layer that contains it.
- **Write to an existing lower file:** the kernel first **copies the whole file up** into the upper layer (copy-up), then modifies the copy. The lower file is never changed. This is **copy-on-write**.
- **Create a new file:** it appears only in the upper layer.
- **Delete a lower file:** the lower layer cannot be changed, so overlayfs puts a **whiteout** in the upper layer, a special character device with major and minor number 0/0 and the same name, which hides the lower file.

```mermaid
%% C12-D03 Overlay filesystem layers and copy-up
%% Used in: C12-L02. Alt text: A merged directory is built from a read-only lower directory and a writable upper directory. Reading an unchanged file comes from the lower layer. Writing to a file copies it up to the upper layer first, and deleting a file leaves a whiteout marker in the upper layer while the lower layer stays untouched.
flowchart TB
    M["merged/ : what the container process sees"]
    U["upperdir (writable, per container)"]
    L["lowerdir (read-only, shared by many containers)"]
    M -->|"read of an unchanged file"| L
    M -->|"read of a changed or new file"| U
    W["write to file from lower"] -->|"1 copy-up whole file"| U
    W -->|"2 modify the copy"| U
    D["delete file from lower"] -->|"whiteout marker (char device 0/0)"| U
    L -.->|"never modified"| L
    classDef ro fill:#e5e7eb,stroke:#4b5563,color:#1c1917
    classDef rw fill:#bbf7d0,stroke:#166534,color:#1c1917
    class L ro
    class U rw
```

*Figure 1. Overlay filesystem layers and copy-up.*

How to read it:

1. The container process only ever sees `merged/`.
2. A read of an untouched file is served from the read-only lower layer, which many containers can share.
3. A write first copies the entire file into the upper layer, then changes the copy; the lower layer stays untouched.
4. A delete leaves a whiteout in the upper layer that hides the lower file.

**Alt text:** A merged view built from a shared read-only lower layer and a per-container writable upper layer, with copy-up on write and a whiteout on delete.

Two consequences matter in practice. Copy-up copies the *whole* file, so appending one line to a 1 GB file in the lower layer makes a 1 GB copy; this is why databases and logs should live on volumes (C12-L12), not in the container's writable layer. And because the upper layer is deleted with the container, everything written there is lost unless it was written to a volume.

### 4.5 chroot versus pivot_root

The root filesystem of the container must become `/` for the process. Two mechanisms exist. **`chroot`** changes the root directory used to resolve paths for one process; it is simple, but a process with enough privilege can escape from it, and the old root stays mounted. **`pivot_root`** swaps the root of the whole *mount namespace* and lets you unmount the old root, so nothing outside remains reachable by path. Runtimes such as runc use `pivot_root` inside a new mount namespace. The lab uses `chroot` inside a new mount namespace because it is a single command; the lesson explains the difference so you know what the real runtime does.

### 4.6 Network namespaces: veth pairs and a bridge

A new network namespace starts with nothing but a loopback interface that is down. To reach it you need a cable: a **veth pair** is a virtual cable with two ends; whatever enters one end comes out of the other. One end stays on the host and the other goes into the namespace. If you have several namespaces, plug the host ends into a **Linux bridge**, a virtual switch, and give the bridge an address that acts as a gateway. This is exactly what the `docker0` bridge is, as C12-L11 explains.

### 4.7 Capabilities and seccomp: a preview

Even "root" inside a container need not be all-powerful. Linux splits root's powers into **capabilities** (for example `CAP_NET_ADMIN` to configure interfaces or `CAP_SYS_ADMIN`, a very broad one). **Seccomp** filters the system calls a process may make. Runtimes drop most capabilities and install a default seccomp profile. C12-L18 shows how to tighten both. For now remember that a container's security comes from *all* these layers together, which is why a container started with extra privileges (`--privileged`) is no longer well isolated.

## 5. Architecture and working principles

### 5.1 One process, three groups of kernel features

Figure 2 shows how the pieces from section 4 combine. The runtime does not run the container; the kernel does. The runtime only sets up the three groups of features and then starts the application process inside them.

```mermaid
%% C12-D02 Namespaces cgroups and overlayfs combined into one container
%% Used in: C12-L02. Alt text: A container process in the middle is surrounded by three groups of kernel features. Namespaces decide what it can see, cgroups decide how much it can use, and an overlay filesystem mounted as its root decides which files it sees. A container runtime sets all three up and starts the process.
flowchart LR
    RT["Container runtime (runc)"] -->|"creates"| NS
    RT -->|"creates"| CG
    RT -->|"mounts"| OV
    subgraph NS["Namespaces: what it can see"]
        N1["pid: own process tree"]
        N2["mnt: own mount table"]
        N3["net: own interfaces"]
        N4["uts: own hostname"]
        N5["ipc, user, cgroup, time"]
    end
    subgraph CG["cgroup v2: how much it can use"]
        G1["memory.max"]
        G2["cpu.max"]
        G3["pids.max"]
    end
    subgraph OV["overlayfs root: which files it sees"]
        O1["lowerdir: read-only image layers"]
        O2["upperdir: writable layer"]
        O3["merged: the root the process sees"]
    end
    NS --> P(("Container process = ordinary Linux process"))
    CG --> P
    OV --> P
```

*Figure 2. Namespaces, cgroups and overlayfs combined into one container.*

How to read it:

1. The runtime (runc, in Docker) is a short-lived helper. It creates the namespaces, creates a cgroup with the requested limits, and mounts an overlay filesystem as the root.
2. The **namespaces** (left top) decide what the process can see: its own process tree, mounts, interfaces and hostname.
3. The **cgroup** (left middle) decides how much memory, CPU and how many processes it may use.
4. The **overlayfs root** (left bottom) decides which files it sees as `/`, with a writable layer above read-only image layers.
5. All three apply to one ordinary Linux process. That process is what `ps` shows on the host.

**Alt text:** A runtime creates namespaces, a cgroup and an overlay root, and all three constrain one ordinary Linux process.

### 5.2 The recipe in eight steps

Whatever tool you use, creating a container means roughly these steps. The lab performs them in this order.

1. **Prepare a root filesystem** (lower layer): a directory tree with the programs the application needs.
2. **Prepare a writable layer**: empty `upper` and `work` directories.
3. **Mount the overlay** to get `merged`.
4. **Create a cgroup** and set `memory.max`, `memory.swap.max`, `cpu.max`, `pids.max`.
5. **Create the network**: a network namespace, a veth pair, a bridge, addresses.
6. **Start the process** in new pid, mount, uts and ipc namespaces (and inside the network namespace), after placing it in the cgroup.
7. **Inside the new mount namespace**, mount `/proc` and make the overlay the root (`chroot` here, `pivot_root` in real runtimes).
8. **Run the application** as the first process (PID 1) of the new PID namespace.

### 5.3 What Docker adds on top

Docker automates the steps and adds conveniences, none of which change the underlying model:

- It **pulls and stores images** as layers and uses them as the `lowerdir` list (C12-L05).
- It **creates and removes** the upper layer for each container.
- It **creates the veth pair** and attaches it to the `docker0` bridge, assigns addresses and sets up forwarding and NAT for published ports (C12-L11).
- It **applies default restrictions**: dropped capabilities and a default seccomp profile.
- It **tracks state**, keeps logs, restarts failed containers and exposes an API.

When something behaves strangely, ask which of the three feature groups it belongs to. A process that cannot see another process is a namespace question. A process that is killed when it allocates memory is a cgroup question. A file that vanishes when the container is removed is an overlayfs question.

## 6. Real-world engineering examples

These are illustrative scenarios.

**The 3 a.m. exit code 137.** The Brewbase `orders-api` restarts nightly with status `Exited (137)`. Because you know what 137 means (128 + 9, SIGKILL) and where the memory limit lives, you check `docker inspect --format '{{.State.OOMKilled}}'` and the cgroup's `memory.events`. If `oom_kill` is greater than zero, the kernel enforced the container's memory limit; the fix is to find the leak or raise the limit, not to blame the platform. If it is zero, something else sent SIGKILL.

**A noisy neighbour.** A report job and the `inventory-api` share a host. Without limits, the report job's CPU use slows the API. A `cpu.max` quota on the job (Docker's `--cpus`) keeps the API responsive, because the kernel schedules the job in capped slices.

**Disk usage that grows in the wrong place.** A team writes uploaded images into the container's own filesystem. The upper layer grows, disappears at the next redeploy, and every copy-up of a large file is slow. Moving the data to a volume fixes both.

**Debugging a container with a minimal image.** The image has no shell, so `docker exec` fails. An engineer uses `nsenter --target <pid> --net` from the host to run the host's `ss` and `curl` inside the container's network namespace. Knowing namespaces makes this possible.

## 7. Technical demonstration

All commands are for **Ubuntu 24.04 on a disposable VM**, run from a normal user account that has `sudo`. Where two terminals are needed, they are labelled. Output shown is typical; numbers differ on your machine.

### 7.1 Namespaces with unshare and nsenter

Terminal 1: start a shell in new PID, mount, UTS and IPC namespaces.

```bash
sudo unshare --fork --pid --mount-proc --uts --ipc bash
```

Inside that shell:

```bash
hostname brewbox      # changes the hostname inside the UTS namespace only
hostname
echo "my PID is $$"
ps -ef
```

```text
brewbox
my PID is 1
UID   PID  PPID  C STIME TTY      TIME CMD
root    1     0  0 10:00 pts/0    00:00:00 bash
root    9     1  0 10:00 pts/0    00:00:00 ps -ef
```

- `--fork` makes `unshare` fork before running `bash`, so `bash` is the first process of the new PID namespace.
- `--mount-proc` creates a new mount namespace and mounts a matching `/proc`, so `ps` shows only this namespace.
- Only `bash` and `ps` exist from this shell's point of view, and `bash` is PID 1.

Terminal 2: look from the host.

```bash
hostname                                   # unchanged on the host
pgrep -a unshare                           # note the unshare PID
ps -ef --forest | grep -A2 'unshare --fork'  # the bash child of unshare has a normal host PID
HOSTPID=<the PID of that bash on the host>
sudo readlink /proc/$HOSTPID/ns/pid /proc/self/ns/pid    # two different pid:[...] numbers
sudo nsenter --target "$HOSTPID" --pid --mount --uts hostname   # prints brewbox
sudo lsns -t pid | head
```

You have shown three things: the same process has PID 1 inside and an ordinary PID outside; the hostname is private to the UTS namespace; and `nsenter` can join an existing namespace from outside, which is what `docker exec` does conceptually. Type `exit` in terminal 1.

**User namespace (optional).** As a normal user:

```bash
unshare --user --map-root-user id
cat /etc/shadow 2>&1 | head -n 1
```

If it works you see `uid=0(root) gid=0(root) groups=0(root)`: you are "root" inside the namespace, but the kernel still treats you as your real user outside, so reading `/etc/shadow` there fails. On Ubuntu 24.04 an AppArmor setting restricts unprivileged user namespaces, and you may get an error mentioning `uid_map`; that restriction is deliberate. Skip this step or relax it only on a disposable VM (`sudo sysctl kernel.apparmor_restrict_unprivileged_userns=0`).

### 7.2 cgroup v2: memory, CPU and PIDs

First confirm the hierarchy is v2:

```bash
stat -fc %T /sys/fs/cgroup
cat /sys/fs/cgroup/cgroup.controllers
```

```text
cgroup2fs
cpuset cpu io memory hugetlb pids rdma misc
```

If `stat` prints `tmpfs`, the host uses cgroup v1 and this lab needs a v2 host. Create a cgroup, enable controllers for its children, and set a 64 MiB limit (64 x 1024 x 1024 = 67,108,864 bytes):

```bash
sudo mkdir /sys/fs/cgroup/c12demo
echo "+memory +cpu +pids" | sudo tee /sys/fs/cgroup/cgroup.subtree_control   # may already be enabled
echo 67108864 | sudo tee /sys/fs/cgroup/c12demo/memory.max
echo 0        | sudo tee /sys/fs/cgroup/c12demo/memory.swap.max
cat /sys/fs/cgroup/c12demo/memory.events
```

Now run a program inside it that tries to hold 200 MiB. The shell puts itself in the cgroup, then `exec` replaces itself with the program, which inherits the cgroup:

```bash
sudo sh -c 'echo $$ > /sys/fs/cgroup/c12demo/cgroup.procs; exec python3 -c "x = b\"x\" * (200 * 1024 * 1024); print(\"allocated\")"'
echo "exit status: $?"
cat /sys/fs/cgroup/c12demo/memory.events
```

```text
Killed
exit status: 137
low 0
high 0
max <number greater than 0>
oom 1
oom_kill 1
```

The kernel enforced the limit: the program never printed `allocated`, it received SIGKILL (exit status 128 + 9 = 137) and `oom_kill` went to 1. The `max` counter shows how many times the limit was hit before the kill. Exact counter values vary.

CPU limit: half of one CPU is `50000` microseconds of quota per `100000` microsecond period.

```bash
echo "50000 100000" | sudo tee /sys/fs/cgroup/c12demo/cpu.max
sudo sh -c 'echo $$ > /sys/fs/cgroup/c12demo/cgroup.procs; exec timeout 5 sh -c "while :; do :; done"'
cat /sys/fs/cgroup/c12demo/cpu.stat
```

`cpu.stat` shows `nr_throttled` and `throttled_usec` greater than zero: the busy loop wanted a full CPU and the kernel paused it in the rest of each period. PID limit:

```bash
echo 5 | sudo tee /sys/fs/cgroup/c12demo/pids.max
sudo sh -c 'echo $$ > /sys/fs/cgroup/c12demo/cgroup.procs; exec bash -c "for i in 1 2 3 4 5 6 7 8; do sleep 20 & done; wait"' 2>&1 | head -n 3
cat /sys/fs/cgroup/c12demo/pids.events
```

Expect `fork: retry: Resource temporarily unavailable` messages, and `max` greater than 0 in `pids.events`. Clean up:

```bash
sudo pkill -f 'sleep 20' ; sleep 1
sudo rmdir /sys/fs/cgroup/c12demo       # works only when no process remains in it
```

### 7.3 overlayfs: lower, upper, copy-up and whiteout

```bash
mkdir -p ~/ovl/{lower,upper,work,merged} && cd ~/ovl
echo "from lower" > lower/a.txt
echo "also lower" > lower/b.txt
sudo mount -t overlay overlay -o lowerdir=$PWD/lower,upperdir=$PWD/upper,workdir=$PWD/work $PWD/merged
ls merged
```

```text
a.txt  b.txt
```

Now change one file, delete another and create a third, all through `merged`:

```bash
echo "changed in merged" | sudo tee merged/a.txt
sudo rm merged/b.txt
echo "brand new" | sudo tee merged/c.txt
echo "--- lower:";  ls lower;  cat lower/a.txt
echo "--- upper:";  ls -l upper
echo "--- merged:"; ls merged
```

```text
--- lower:
a.txt  b.txt
from lower
--- upper:
-rw-r--r-- 1 root root 18 ... a.txt
c--------- 1 root root  0, 0 ... b.txt
-rw-r--r-- 1 root root 10 ... c.txt
--- merged:
a.txt  c.txt
```

Read it carefully. `lower` is untouched: `a.txt` still says "from lower", and `b.txt` still exists there. `upper` holds the changed copy of `a.txt` (copy-up), the new `c.txt`, and a **whiteout** for `b.txt`: a character device with major, minor `0, 0` (`ls -l` prints `c` and `0, 0`). `merged` shows the combined result. Unmount and remove:

```bash
sudo umount ~/ovl/merged && cd ~ && sudo rm -rf ~/ovl
```

Do not edit `upper` or `lower` while the overlay is mounted; the result is undefined.

### 7.4 A network namespace wired to a bridge

```bash
sudo ip netns add c12ns
sudo ip link add br-c12 type bridge
sudo ip addr add 192.168.77.1/24 dev br-c12
sudo ip link set br-c12 up
sudo ip link add veth-host type veth peer name veth-c12
sudo ip link set veth-host master br-c12
sudo ip link set veth-host up
sudo ip link set veth-c12 netns c12ns
sudo ip netns exec c12ns ip addr add 192.168.77.2/24 dev veth-c12
sudo ip netns exec c12ns ip link set veth-c12 up
sudo ip netns exec c12ns ip link set lo up
ping -c 1 192.168.77.2
sudo ip netns exec c12ns ping -c 1 192.168.77.1
```

Both pings should report `1 received`. The bridge `br-c12` is a virtual switch with the host's address `192.168.77.1`; one end of the veth cable is plugged into it and the other end is inside the namespace. The namespace sees only `lo` and `veth-c12`:

```bash
sudo ip netns exec c12ns ip -br addr
```

```text
lo               UNKNOWN        127.0.0.1/8 ::1/128
veth-c12@if<N>   UP             192.168.77.2/24
```

Remove it all later with `sudo ip netns del c12ns; sudo ip link del br-c12` (deleting the namespace destroys the veth pair).

### 7.5 Putting it together

The lab (`C12-LAB02`) automates the full recipe from section 5.2. Its core is the following. A BusyBox root filesystem forms the lower layer (BusyBox is one small static program that provides `sh`, `ls`, `ps`, `ping` and more), the overlay is mounted, a cgroup is prepared, and one command starts the container:

```bash
sudo sh -c "echo \$\$ > /sys/fs/cgroup/c12demo/cgroup.procs; \
  exec ip netns exec c12ns unshare --fork --pid --mount --uts --ipc \
  sh -c 'mount -t proc proc $PWD/merged/proc; hostname brewbox; exec chroot $PWD/merged /bin/sh'"
```

Reading it from the inside out: `chroot` makes the overlay the root and runs BusyBox `sh`; `unshare` gives it new PID, mount, UTS and IPC namespaces (the mount namespace is private, so the `/proc` mount is invisible to the host); `ip netns exec` runs all of that inside the `c12ns` network namespace; and the first `echo` put the process into the cgroup before it started. The shell you get is PID 1, has hostname `brewbox`, sees the overlay as `/`, has only the veth interface, and is limited to 64 MiB. That is a container.

## 8. Hands-on lab

**C12-LAB02: Make a container with nothing but the kernel** (tier: local-vm, free, about 75 to 90 minutes). Full instructions: `labs/LAB02_Make_A_Container_With_Nothing_But_The_Kernel/README.md`.

Summary: using only `unshare`, `ip`, `mount` and a BusyBox root filesystem, you build a shell that has its own PID, mount, UTS, IPC and network namespaces, runs on an overlayfs root, is limited to 64 MiB of memory, and is wired to a Linux bridge. A memory hog inside is OOM-killed. `check.sh` verifies that PID 1 inside is the shell, the hostname differs from the host, the container can reach the bridge address, `oom_kill` is greater than zero, a changed file was copied up, and a deleted file left a whiteout.

Quick start (Bash, Ubuntu 24.04 VM, uses `sudo`):

```bash
cd labs/LAB02_Make_A_Container_With_Nothing_But_The_Kernel
bash setup.sh        # builds ~/c12-lab02/lower (BusyBox root), upper, work, merged; may apt-get install busybox-static
# build the container by hand following the README (or read solution.sh), capture output to ~/c12-lab02/results.txt
bash check.sh        # PASS/FAIL lines; exits non-zero if anything fails
bash cleanup.sh      # unmounts, removes cgroup, namespace, bridge and the folder
bash check.sh --cleaned
```

**Honest status:** the scripts were syntax-checked (`bash -n`, ShellCheck), but the namespace, cgroup and overlay commands were written on a machine without a Linux kernel and have **not** been executed by the author. Treat them as unvalidated until run on Ubuntu 24.04, and report any difference as a finding.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ps` inside still lists host processes | `/proc` was not remounted in the new PID and mount namespaces | Use `--mount-proc`, or `mount -t proc proc <root>/proc` after `unshare --mount` |
| `$$` is not 1 inside the new PID namespace | `--fork` is missing, so the shell is not the first process in the namespace | Add `--fork` to `unshare` |
| `unshare: write failed /proc/self/uid_map: Operation not permitted` | AppArmor restricts unprivileged user namespaces on Ubuntu 24.04 | Run with `sudo`, or relax the sysctl on a disposable VM only |
| `stat -fc %T /sys/fs/cgroup` prints `tmpfs` | The host runs cgroup v1 | Use a cgroup v2 host (Ubuntu 22.04 or newer); do not try to run this lab on v1 |
| `echo +memory > cgroup.subtree_control` fails with `Device or resource busy` | A non-root parent cgroup contains processes (the no-internal-process rule) | Create the cgroup directly under `/sys/fs/cgroup`, as the lab does |
| `memory.max: No such file or directory` | The memory controller is not enabled for children | Enable it in the parent's `cgroup.subtree_control` and confirm in `cgroup.controllers` |
| `rmdir: Device or resource busy` on a cgroup | A process is still in it | Kill the processes (`echo 1 > cgroup.kill`) and retry |
| `mount: wrong fs type ... overlay` | The overlay module is not loaded | `sudo modprobe overlay` |
| `mount: ... workdir and upperdir must be on the same filesystem` or `invalid argument` | The work directory is on a different filesystem, is not empty, or paths are relative | Use empty directories on the same filesystem and absolute paths |
| Deleted file is back after remount | You edited `upper` directly while mounted, or removed the whiteout | Delete only through `merged` |
| `Cannot open network namespace "c12ns": No such file or directory` | The namespace was not created or was deleted | `ip netns list`; `ip netns add` again |
| `ping: sendto: Network is unreachable` inside | The veth end inside is down or has no address | Bring up `lo` and the veth inside the namespace and assign the address |

**Debugging method.** Decide which feature group is involved (section 5.3). For namespaces compare `readlink /proc/<pid>/ns/<type>` for two processes. For cgroups read `cgroup.procs` to see what is in the cgroup and `memory.events` for what happened. For overlayfs list `upper` to see exactly what the container changed. For networking run `ip netns exec <ns> ip -br addr` and `ip -br link` on the host to see both ends.

## 10. Best practices

- **Always read container problems through the three feature groups:** what it sees, what it may use, which files it has.
- **Set limits on purpose.** A container without `memory.max` can take the whole host's memory; set memory, CPU and PID limits for every long-running service.
- **Hosts must run cgroup v2.** Check with `stat -fc %T /sys/fs/cgroup`.
- **Keep data off the writable layer.** Use volumes for anything that must survive or grow (C12-L12).
- **Do not treat a hand-made container as secure.** It lacks dropped capabilities, seccomp and a user namespace; use a real runtime for real workloads.
- **Practise on a disposable VM** and clean up cgroups, mounts, namespaces and bridges after each experiment.
- **Use `nsenter` for debugging** instead of installing tools into production images.
- **Remember the exit code arithmetic:** 137 is 128 + 9 (SIGKILL, often the OOM killer); 143 is 128 + 15 (SIGTERM).

## 11. Knowledge check

Answers are in `exercises/L02_answers.md`.

1. **(Multiple choice)** Which namespace gives a process its own hostname?
   a) pid  b) mnt  c) uts  d) net

2. **(Multiple choice)** In `memory.events`, which counter shows that the kernel killed a process in the cgroup for exceeding its memory limit?
   a) max  b) high  c) oom_kill  d) low

3. **(Conceptual)** Why does `unshare --pid bash` need `--fork`, and why does `ps` still show host processes unless `/proc` is remounted?

4. **(Conceptual)** Explain overlayfs copy-on-write using the terms lowerdir, upperdir and whiteout. Why can writing one byte to a large lower file be expensive?

5. **(Calculation)** Write the value to put in `memory.max` for a 256 MiB limit, and the value for `cpu.max` that allows one quarter of a CPU with a 100 ms period.

6. **(Scenario)** A container shows `Exited (137)` and `OOMKilled: false`. Describe how you would work out what sent SIGKILL, using what you learned in this lesson.

7. **(Scenario)** A team stores uploaded customer images in the container's own filesystem and sees slow writes and lost files after redeploys. Explain both effects with overlayfs terms and propose a fix.

8. **(Practical)** Write the commands to create a network namespace `ns1`, connect it to a bridge `br1` with a veth pair, give the namespace `10.50.0.2/24` and the bridge `10.50.0.1/24`, and prove connectivity.

9. **(Conceptual)** Name the three groups of kernel features a container runtime combines, give one example of each, and say what is still missing from a hand-made container compared with a Docker container.

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants proof, before adopting containers, that the isolation and limits are real kernel behaviour. You will deliver a hand-made container and a one-page explanation.

**Requirements.**

1. Complete **C12-LAB02** so that `check.sh` prints PASS for every check: PID 1 inside is the shell, hostname `brewbox` differs from the host, the container reaches `192.168.77.1`, a memory hog is killed with status 137 and `oom_kill` is greater than 0.
2. Show copy-on-write: a file modified inside appears changed in `upper` and unchanged in `lower`, and a deleted file leaves a whiteout.
3. Write `explain.md` (150 to 250 words) that maps each property of your container to the kernel feature that provides it, and lists two things a real runtime adds that your container lacks.
4. In `explain.md`, answer: "Does the 64 MiB limit apply to the hog only?" with evidence from your run (which processes were in the cgroup).
5. `bash cleanup.sh` followed by `bash check.sh --cleaned` prints PASS for every line.

Acceptance: all `check.sh` checks pass before cleanup and after cleanup `--cleaned` passes; the explanation names each feature correctly. Hints: `exercises/L02_hints.md`. Reference solution: `exercises/L02_solution.md`.

## 13. Lesson summary

- A container is not a kernel object. It is an ordinary process with namespaces (what it sees), cgroups (what it may use) and a root filesystem built from layers.
- Namespaces: pid, mnt, uts, ipc, net, user, cgroup and time. `unshare` creates them, `nsenter` joins them, `lsns` and `/proc/<pid>/ns` show them. `--fork` and a fresh `/proc` are needed for a believable PID namespace.
- cgroup v2 is one tree at `/sys/fs/cgroup`. Limits are files: `memory.max`, `memory.swap.max`, `cpu.max`, `pids.max`. The OOM killer sends SIGKILL and `memory.events` records `oom_kill`; exit status 137 is 128 + 9. cgroup v1 is deprecated.
- overlayfs stacks read-only `lowerdir` layers under a writable `upperdir`. Writes copy the whole file up; deletes leave whiteouts; the lower layer is never changed.
- `chroot` changes a path root; `pivot_root` swaps the mount-namespace root and is what real runtimes use.
- veth pairs and a Linux bridge connect a network namespace to the host, which is how `docker0` works.
- Capabilities and seccomp restrict even root inside a container; they come back in C12-L18.

**Next:** C12-L03 shows which programs (dockerd, containerd, the shim and runc) automate this recipe and the OCI standards they follow.

## 14. Further learning

All optional.

- **Containers From Scratch** (Liz Rice, GOTO 2018): a live-coded talk that builds a container with the same kernel features. https://www.youtube.com/watch?v=8fi7uSYlOdc
- **iximiuz Labs** (Ivan Velichko): hands-on playgrounds about namespaces, cgroups and container internals, with a free tier. https://labs.iximiuz.com/
- **NIST SP 800-190: Application Container Security Guide** (NIST): explains the isolation model and its risks in more depth. https://csrc.nist.gov/pubs/sp/800/190/final
- **Docker documentation** (Docker Inc.): the pages on storage drivers and resource constraints show how Docker uses overlayfs and cgroups. https://docs.docker.com/
