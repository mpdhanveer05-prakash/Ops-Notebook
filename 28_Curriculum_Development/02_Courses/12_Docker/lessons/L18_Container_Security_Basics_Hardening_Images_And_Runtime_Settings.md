---
id: C12-L18
course: C12
module: C12-M6
title: Container security basics - hardening images and runtime settings
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C12-L17]
environment: local-containers
cost: "Free. Public images only; Trivy and Docker Engine are free."
tools: ["Docker Engine 26 or newer with Compose v2", "Trivy", "curl, Python 3 with PyYAML (for the offline lab checks)", "Ubuntu 24.04 (VM, WSL2 or native)"]
diagrams: [C12-D14]
labs: [C12-LAB18]
deprecations: [DEP-52]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Container security basics - hardening images and runtime settings

## 1. Lesson introduction

A developer wants to see Brewbase's containers in a friendly web dashboard. The setup instructions say: run the dashboard with `-v /var/run/docker.sock:/var/run/docker.sock`. It works in thirty seconds. A month later a vulnerability in the dashboard's web framework lets a stranger run commands inside the dashboard container. The stranger finds the Docker socket, asks the Docker daemon to start a new container with the host's whole filesystem mounted, and now owns the server and every container on it, including the database.

Nothing in that story required a "container escape" exploit. The container was allowed to ask the most privileged program on the machine to do anything. Most real container incidents look like this: an ordinary application bug, followed by privileges the container never needed.

This lesson teaches the **basics that every image and every container should have**, before the specialised supply-chain material of C21. You will build a threat model of a container in three layers (what is in the image, what it may do at run time, what it can reach on the host), apply a short list of controls to each, and prove the result by inspecting and scanning it. The controls are mostly one-line changes; the skill is knowing which line addresses which threat and what each one breaks if you apply it carelessly.

**The problem this lesson solves:** a container is a process with a restricted view of the system, not a security boundary by itself. Its defaults favour convenience. Hardening replaces those defaults with the minimum the application needs, so that a flaw in the application does not become a compromise of the host.

## 2. Prerequisites

- [C12-L17](L17_Image_Optimisation_Measured.md): minimal base images, and why you measure what you change.
- C12-L02: namespaces, cgroups and capabilities at a first glance (the lab there previewed them).
- C02: Linux users, UIDs, file permissions and `chmod`/`chown`.

**Self-check:**

1. What does it mean for a process to run as UID 0? (It is root: it passes permission checks that only root passes, subject to the capabilities it holds.)
2. What limits how much memory a container can use? (A cgroup memory limit set with `--memory`; without one the container can use host memory until the kernel kills something.)
3. Why is a secret in an `ENV` instruction of a Dockerfile a problem? (It is stored in the image metadata and visible with `docker history` and `docker inspect` to anyone who can pull or inspect the image.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Harden an image by running as a non-root user, minimising its contents and keeping secrets out of layers.
2. Restrict a running container with dropped capabilities, no-new-privileges, a read-only root filesystem, and memory, CPU and PID limits.
3. Scan an image with Trivy, interpret severity and fixability, and remediate the findings that matter.
4. Explain why mounting the Docker socket or running `--privileged` is equivalent to root on the host.

## 4. Conceptual explanation

### 4.1 A threat model in three bands

A **threat model** is a short, honest answer to "what could go wrong, and where do I put a barrier?". For a container it is useful to divide the problem into three bands, which the diagram in section 5 shows:

1. **Image contents.** Everything baked in at build time: packages with known vulnerabilities, secrets accidentally copied in, a default user of root.
2. **Runtime privileges.** What the running process may do: which Linux capabilities it holds, which system calls it may make, whether it can write to its filesystem, how many resources it may use.
3. **Host access.** What the container is connected to: the Docker socket, host directories, host namespaces, privileged mode, and the daemon itself running as root.

An attacker who finds a flaw in the application starts at the top of band 1 and tries to move down. Each control in this lesson removes one step. No single control is enough; the point of layers is that a mistake in one is not fatal.

Remember the root cause: containers on one host **share the host kernel**. A virtual machine has its own kernel behind a hypervisor; a container has namespaces and cgroups on the shared kernel. A kernel vulnerability, or a permission the container should not have, is therefore a host problem. That is why least privilege matters more for containers than for VMs.

### 4.2 Run as a non-root user (with a numeric UID)

By default a container's main process runs as root (UID 0) **inside** its user namespace; with a standard Docker setup there is no user namespace remapping, so UID 0 in the container is UID 0 on the host, restricted only by capabilities, seccomp and the other controls. A flaw in a root process starts the attacker at the strongest position available.

The fix is the `USER` instruction, with a **numeric** UID and GID:

```dockerfile
FROM node:22-slim
WORKDIR /app
COPY --chown=10001:10001 package.json server.js ./
USER 10001:10001
CMD ["node", "server.js"]
```

Why numeric? Systems that must decide "is this root?" before starting a container, for example Kubernetes' `runAsNonRoot` check, can compare a number with zero but cannot resolve a user name inside an image they have not started. A name that does not exist in `/etc/passwd` also fails at start. Pick a UID above any range the base image uses; 10001 is a common convention. Files the application must write need to belong to that UID, or be on a `tmpfs` or volume it can write to. Files it only reads should belong to root and **not** be writable by the application, so that a compromised process cannot rewrite its own code.

**Non-root is not rootless.** A **non-root container** runs its process as a non-root user, but the Docker daemon on the host still runs as root, and a breakout lands as root on the host. A **rootless engine** (rootless Docker or Podman, next module) runs the daemon and the containers as an unprivileged host user, so even root inside the container maps to an unprivileged UID on the host. They address different things and are used together.

**Binding low ports without root.** A non-root process cannot normally bind a port below 1024. Do not give the process root for this: listen on a port above 1024 inside the container (8080, 3000) and map it with `-p 80:8080`. If you must bind a low port, add back exactly one capability, `NET_BIND_SERVICE` (section 4.3). Recent Docker releases also set the kernel setting `net.ipv4.ip_unprivileged_port_start` to 0 inside a container's network namespace, so low ports may work without a capability; do not rely on that, because other engines and orchestrators differ.

### 4.3 Capabilities: split root into pieces, and keep the ones you need

Linux divides the powers of root into about forty **capabilities**, each controlling one kind of privileged operation: `CHOWN` (change file owners), `NET_RAW` (use raw sockets, for example to forge packets), `SYS_ADMIN` (a very broad bucket that includes mounting filesystems), `NET_BIND_SERVICE` (bind ports below 1024), and so on. Docker starts a container with a **default set** of fourteen: `AUDIT_WRITE`, `CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `FSETID`, `KILL`, `MKNOD`, `NET_BIND_SERVICE`, `NET_RAW`, `SETFCAP`, `SETGID`, `SETPCAP`, `SETUID` and `SYS_CHROOT`. That set favours compatibility; a typical web service needs almost none of it.

The accepted practice is **deny by default**:

```bash
docker run --cap-drop ALL --cap-add NET_BIND_SERVICE ...
```

In Compose: `cap_drop: [ALL]` and, if needed, `cap_add: [NET_BIND_SERVICE]`. Test that the service still works; if it fails with `Operation not permitted`, the error and `strace` or the logs tell you which operation, and you add back that one capability, not `ALL`. A process running as non-root with all capabilities dropped has very little it can do beyond its own data.

### 4.4 no-new-privileges, seccomp and Linux security modules

Three more barriers work at the kernel boundary.

- **`no-new-privileges`** (`--security-opt no-new-privileges`, Compose `security_opt: ["no-new-privileges:true"]`). A flag on the process that stops it, and everything it starts, from gaining privileges through `execve`: a setuid binary (such as `su` or `sudo`) or a file with capabilities no longer raises the process's rights. It costs almost nothing and blocks a classic escalation path.
- **seccomp** filters **system calls**. Docker applies a **default profile** that blocks a few dozen calls that ordinary applications do not need and that have been used in attacks (for example, loading kernel modules). Never switch it off for convenience (`--security-opt seccomp=unconfined`); if a legitimate program needs a blocked call, write a profile that adds only that call.
- **AppArmor** (Ubuntu, Debian) or **SELinux** (RHEL family, including Rocky) are Linux security modules that confine what a process may touch even if it runs as root. Docker applies a default AppArmor profile (`docker-default`) on hosts that use it, and labels container processes under SELinux. Do not disable them (`apparmor=unconfined`, `--security-opt label=disable`) to silence a permission error; fix the label or the mount (the `:z` and `:Z` volume options on SELinux hosts, which the Podman lesson revisits).

### 4.5 A read-only root filesystem and resource limits

If an attacker cannot write to the container's filesystem, they cannot drop tools, modify the application or persist. Run the container with `--read-only` (Compose `read_only: true`). The application usually needs a few writable places, such as `/tmp`; give them as **tmpfs** mounts (`--tmpfs /tmp`, Compose `tmpfs: [/tmp]`), which live in memory and vanish when the container stops, or as named volumes for data that must persist. If the application fails with `EROFS: read-only file system`, the message names the path that needs a tmpfs or a volume.

**Resource limits** protect the host from a runaway or malicious container: `--memory 128m` (exceeding it gets the process killed by the kernel's out-of-memory killer, which typically shows as exit code 137), `--cpus 0.5` (caps CPU time), and `--pids-limit 100` (caps the number of processes, which stops a fork bomb). Without limits one container can take the whole host's memory or process table. Set them from measurement, not guesswork: observe real use with `docker stats`, then allow headroom.

### 4.6 Two settings that are equivalent to root on the host

**Mounting the Docker socket** (`/var/run/docker.sock`) into a container gives that container the full Docker API. The API can start a new container with any option, including `--privileged` and a bind mount of the host's root directory. Anyone who controls a process with the socket controls the host. The same is true of membership in the `docker` group on the host: it is root-equivalent, and you should grant it only as you would grant `sudo`. If a tool really needs to talk to Docker (a CI agent, a dashboard), isolate it: use a socket proxy that allows only the API calls required, run it on a dedicated host, or use a rootless engine so the "root" it obtains is unprivileged.

**`--privileged`** gives the container all capabilities, access to all host devices, and relaxes seccomp and the Linux security modules. It exists for tools that manage the host, not for applications. A privileged container can mount the host's disks and read or write anything. Related flags have the same flavour: `--pid=host`, `--net=host`, `--ipc=host`, `--userns=host` where remapping is on, and bind mounts of `/`, `/etc`, `/proc` or `/sys`. When you meet any of them in a Compose file or a tutorial, treat it as a finding to be justified in writing.

### 4.7 Secrets: never in the image, never in ENV

A **secret** is a value that grants access: a password, a token, a private key. Containers leak them in three ways.

- **`ENV` and `ARG` in the Dockerfile.** `ENV DB_PASSWORD=...` is stored in the image configuration. `docker history --no-trunc IMAGE` and `docker inspect IMAGE` show it to anyone who can pull the image. An `ARG` used in a `RUN` also appears in `docker history`. Deleting the value in a later layer does not help, because the earlier layer and the metadata remain.
- **`COPY . .` with a `.env` or key file in the build folder.** The file becomes part of a layer. A `.dockerignore` listing `.env`, `*.pem` and similar files prevents it.
- **Runtime `-e SECRET=...`.** Better than baking it in, but still visible with `docker inspect`, in `/proc/<pid>/environ`, in crash dumps, and inherited by every child process.

The safer patterns:

- **Build-time secrets** (for example a private package registry token) use a BuildKit secret mount, which is available to one `RUN` instruction and never written to a layer:

  ```dockerfile
  RUN --mount=type=secret,id=npmrc,target=/root/.npmrc npm ci --omit=dev
  ```

  ```bash
  docker build --secret id=npmrc,src=$HOME/.npmrc -t orders:secure .
  ```

- **Runtime secrets as files.** The orchestrator or Compose mounts the secret as a read-only file, typically under `/run/secrets/NAME`, and the application reads the file (many images support a `..._FILE` environment variable naming the path). In Compose a top-level `secrets:` entry with `file:` and a service-level `secrets:` list does this. The value is not in `docker inspect` output (only the path is), and the file system of the container does not persist it. This is the pattern the lab uses.

A secret that has ever been committed or baked into a pushed image is compromised: **rotate it**, then fix the build. Scanners can find some of them (`trivy image --scanners secret`), but the safe habit is prevention.

### 4.8 Scanning with Trivy: read the result, do not just count it

A scanner compares the packages in an image with databases of known vulnerabilities (CVEs). Trivy is a free, open-source scanner that does this for images, file systems, repositories and Kubernetes clusters, and also checks for exposed secrets and misconfigurations. Docker Scout (`docker scout cves IMAGE`) and Grype are alternatives with the same idea.

```bash
trivy image orders:slim
```

Linux command. The output lists, per target (the operating system packages, then each language ecosystem found), a table with the **library**, the **vulnerability ID**, the **severity** (UNKNOWN, LOW, MEDIUM, HIGH, CRITICAL), the **installed version** and the **fixed version** (empty if no fix exists). Three flags make the output actionable:

| Flag | Effect | Why |
|---|---|---|
| `--severity HIGH,CRITICAL` | Show only these levels | Focus on what matters first |
| `--ignore-unfixed` | Hide findings that have no fixed version yet | You cannot act on them; track them separately |
| `--exit-code 1` | Exit with status 1 if any finding remains after filters | Turns a scan into a pipeline gate |

**How to read the findings.** Ask four questions about each: (1) *Is a fix available?* Fixable findings are your action list. (2) *Where is it?* A finding in an operating-system package in the base image is fixed by rebuilding on an updated base (`docker build --pull`) or choosing a smaller base, as in the last lesson; a finding in an application dependency is fixed by upgrading that dependency. (3) *Is it reachable?* A vulnerability in a package your service never loads is lower priority than one in the code path that handles requests, but do not decide reachability lightly. (4) *Is the severity right for you?* Scanner severity is generic; your exposure may raise or lower it.

**Remediation in order of effort:** rebuild on a fresh base image; remove packages you do not need (a minimal base removes most findings); update application dependencies; and only then suppress.

**Suppression must be explicit.** A `.trivyignore` file lists vulnerability IDs to skip. Every entry needs a comment with the reason, an owner and a review date, and recent Trivy versions can expire an entry on a date (`CVE-ID exp:YYYY-MM-DD`; check your version). An unexplained ignore list is a hole that grows quietly.

**A scan is a snapshot.** The database changes daily and a clean scan today does not mean a clean scan next month, so scan in CI on every build and on a schedule for images already deployed.

### 4.9 Signing, trust and checklists

Older tutorials tell you to set `DOCKER_CONTENT_TRUST=1`. **Docker Content Trust**, built on the Notary v1 project, is deprecated and, according to the course research, scheduled for a full shutdown on 2026-12-08 (DEP-52); do not build new processes on it. Image signing and verification today use Cosign (Sigstore) or Notation, with policy enforcement in the platform; they are covered in C21. Until then the basic defence is to pull from trusted registries, deploy by digest (L16), and scan.

Two free checklists summarise the controls: the **CIS Docker Benchmark** (a detailed audit list for the host, daemon, images and runtime) and the **OWASP Docker Security Cheat Sheet** (a shorter list of the same ideas). Use them to review a setup after you have built the mental model above, not instead of building it.

**What hardening costs.** Each control can break a legitimate feature. A read-only root breaks software that writes next to its binary; dropping all capabilities breaks images that start as root and `chown` files at start-up; a non-root user breaks bind mounts owned by root; memory limits that are too low produce out-of-memory kills. The right workflow is to apply controls **one at a time**, run the tests, and read the first error carefully. The lab does exactly this.

## 5. Architecture and working principles

### 5.1 Attack surface and controls

The diagram shows the path from a flaw in the application to root on the host and the control that blocks each step.

```mermaid
%% C12-D14 Container attack surface and hardening controls
%% Used in: C12-L18. Alt text: A top-to-bottom diagram in three bands. The image band lists contents, secrets and a non-root user with scanning and minimal bases as controls; the runtime band lists capabilities, seccomp, read-only filesystem and resource limits; the host band lists the Docker socket, privileged mode and the daemon with rootless mode as the control. Arrows show an attacker moving from the application through the container toward the host, and each control blocks one step.
flowchart TB
    A["Attacker reaches the application<br/>(vulnerable library, stolen token)"]
    subgraph IMG["Band 1: image contents (build time)"]
        I1["Packages and libraries<br/>control: minimal base, rebuild, Trivy scan"]
        I2["Secrets baked into layers or ENV<br/>control: build secrets, runtime secret files"]
        I3["Process starts as root<br/>control: USER with numeric non-root UID"]
    end
    subgraph RUN["Band 2: runtime privileges (run time)"]
        R1["Extra Linux capabilities<br/>control: cap_drop ALL, add back only what is needed"]
        R2["Privilege gain and risky system calls<br/>control: no-new-privileges, default seccomp and AppArmor or SELinux"]
        R3["Writing tools or malware into the container<br/>control: read-only root, tmpfs for /tmp"]
        R4["Resource exhaustion<br/>control: memory, CPU and PID limits"]
    end
    subgraph HOST["Band 3: host access"]
        H1["Docker socket mounted into the container<br/>control: never mount it; use a restricted proxy"]
        H2["Privileged mode, host namespaces, host paths<br/>control: never use for applications"]
        H3["Daemon runs as root<br/>control: rootless engine, user namespaces"]
    end
    A --> I1
    A --> I2
    I1 --> I3
    I2 --> I3
    I3 --> R1
    R1 --> R2
    R2 --> R3
    R3 --> R4
    R4 --> H1
    R4 --> H2
    H1 --> H3
    H2 --> H3
    H3 --> X["Root on the host"]
    classDef band fill:#e0f2fe,stroke:#0369a1,color:#1c1917
    classDef goal fill:#fecaca,stroke:#991b1b,color:#1c1917
    class I1,I2,I3,R1,R2,R3,R4,H1,H2,H3 band
    class X goal
```

*Figure C12-D14. Three bands between a flaw in the application and root on the host, with the control that addresses each step.*

1. The attacker starts at the application. Vulnerable packages and exposed secrets in the image (band 1) give a way in or a way to move further; minimal bases, scanning and secret handling reduce them.
2. A process that starts as root begins with the most power. A numeric non-root `USER` removes that starting point.
3. In band 2 the container's privileges decide what the attacker can do after taking over the process: capabilities, privilege-gaining executables, system calls, writes to the filesystem, resource use. Dropping capabilities, `no-new-privileges`, the default seccomp and security-module profiles, a read-only root and limits narrow each.
4. Band 3 is the host: the Docker socket and privileged mode turn a contained process into a host administrator in one step. They must not appear at all for application containers.
5. The last control is the daemon itself: a rootless engine means that even a full escape ends as an unprivileged user.

**Alt text:** a flow from an attacker at the application down through image, runtime and host bands to root on the host, with one control named at each step.

### 5.2 A controls table: threat, setting, and what can break

| Control | Docker CLI | Compose | Limits which threat | Typical breakage and fix |
|---|---|---|---|---|
| Non-root user | `--user 10001:10001` or `USER` | `user:` | Root-level start | Bind-mounted files owned by root: `chown` or use volumes |
| Drop capabilities | `--cap-drop ALL --cap-add X` | `cap_drop`, `cap_add` | Raw sockets, file ownership changes, mounts | `Operation not permitted`: add back only that capability |
| No new privileges | `--security-opt no-new-privileges` | `security_opt` | setuid and file-capability escalation | Programs that rely on `sudo` or `su` inside the container stop working |
| Read-only root | `--read-only` | `read_only: true` | Dropping tools, tampering | `EROFS`: add a `tmpfs` or a volume at that path |
| Resource limits | `--memory`, `--cpus`, `--pids-limit` | `mem_limit`, `cpus`, `pids_limit` | Denial of service to the host | OOM kill (exit 137): raise the limit from measured use |
| Default seccomp and LSM | on by default | on by default | Dangerous system calls, file access | Only disable with a narrow replacement profile |
| No socket, no `--privileged` | omit | omit | Full host takeover | Replace with a proxy or a purpose-built tool |

## 6. Real-world engineering examples

**Example 1: the dashboard and the socket.** The story in section 1. The remediation is a short list: remove the socket mount; if the dashboard must show container state, run a proxy that exposes only read-only `GET` endpoints for containers; update the dashboard; run it as non-root with all capabilities dropped; and put it on its own network. The incident review records which control would have stopped each step.

**Example 2: the secret in `docker history`.** A developer adds `ENV STRIPE_KEY=...` to make a test pass and pushes the image to a public repository. The key is read by anyone who runs `docker history`. The response is to rotate the key immediately, delete the image tags, and change the pipeline so that images are scanned for secrets and secrets arrive only as runtime files. Note the order: **rotation first**, because the image may already have been pulled.

**Example 3: the scanner that cried wolf.** A team's pipeline fails every build because of 200 findings, most with no fix available. They move to a minimal base (fewer packages), add `--ignore-unfixed --severity HIGH,CRITICAL` to the gate, and track unfixable findings in a separate weekly report. Failing builds drop to the cases where a fix really exists, and the team starts to trust the gate.

**Example 4: hardening that broke the start-up.** A team adds `cap_drop: [ALL]` and `read_only: true` to every service in one commit. Three services fail: one image's entrypoint script runs `chown` at start-up (needs `CHOWN`), one writes a PID file next to its binary (needs a tmpfs), one binds port 80 as non-root (needs a higher port). They revert, apply one control per commit with a test run each, and fix each cause at its root: the `chown` moves to build time, the PID file path moves to `/tmp`, the port moves to 8080.

*These are illustrative scenarios, not reports about named organisations.*

## 7. Technical demonstration

All commands run on **Ubuntu 24.04 with Docker Engine** on a disposable machine (the socket demonstration in 7.6 is safe only there). Outputs show the shape; versions and IDs will differ.

### 7.1 See the defaults

```bash
docker run --rm node:22-slim id
docker run --rm alpine:3.20 sh -c 'grep Cap /proc/self/status'
```

```text
uid=0(root) gid=0(root) groups=0(root)
CapInh:	<hex>
CapPrm:	<hex>
CapEff:	<hex>
CapBnd:	<hex>
CapAmb:	0000000000000000
```

The first line shows that the default process is root. The second prints the process's capability sets as hexadecimal bit masks (`CapEff` is the effective set, the one that counts). Decode a mask with `capsh --decode=<hex>` (package `libcap2-bin`) to see the fourteen default names from section 4.3.

### 7.2 Drop capabilities and watch what changes

```bash
docker run --rm --cap-drop ALL alpine:3.20 sh -c 'grep CapEff /proc/self/status; chown nobody /tmp'
```

```text
CapEff:	0000000000000000
chown: /tmp: Operation not permitted
```

With every capability dropped the effective set is all zeros, and even root inside the container cannot change a file's owner. Add back one capability to see it work: `--cap-drop ALL --cap-add CHOWN`.

### 7.3 Read-only root and tmpfs

```bash
docker run --rm --read-only alpine:3.20 sh -c 'touch /x'
docker run --rm --read-only --tmpfs /tmp alpine:3.20 sh -c 'touch /tmp/x && echo written'
```

```text
touch: /x: Read-only file system
written
```

The first shows the read-only root; the second shows the standard solution for places an application must write.

### 7.4 Limits

```bash
docker run --rm --memory 32m --memory-swap 32m node:22-slim \
  node -e "const a=[]; for(;;) a.push(Buffer.alloc(1e6, 1))"
echo "exit code: $?"
```

```text
exit code: 137
```

`--memory-swap` equal to `--memory` disables swap use so the limit bites. The kernel's out-of-memory killer stops the process, and the exit code is 128 + 9 (SIGKILL), commonly 137. Confirm the cause with `docker inspect` on a stopped container: `{{.State.OOMKilled}}` is `true`. For processes, `--pids-limit 20` makes `fork` fail with `Resource temporarily unavailable` once the limit is reached.

### 7.5 Put them together and inspect

```bash
docker run -d --name hardened --user 10001:10001 --read-only --tmpfs /tmp \
  --cap-drop ALL --security-opt no-new-privileges:true \
  --memory 128m --cpus 0.5 --pids-limit 100 -p 127.0.0.1:18090:3000 \
  -v "$PWD/server.js:/app/server.js:ro" -w /app node:22-slim node server.js
docker inspect -f 'user={{.Config.User}} ro={{.HostConfig.ReadonlyRootfs}} cap_drop={{.HostConfig.CapDrop}} sec={{.HostConfig.SecurityOpt}} mem={{.HostConfig.Memory}} pids={{.HostConfig.PidsLimit}}' hardened
```

```text
user=10001:10001 ro=true cap_drop=[ALL] sec=[no-new-privileges:true] mem=134217728 pids=100
```

`134217728` is 128 x 1024 x 1024 bytes: Docker stores the limit in bytes. This `docker inspect` line is the evidence the lab asks for: it proves what the engine applied, which is stronger than reading your Compose file. (`server.js` is the stand-in from the lab; any small Node file works.) Remove it with `docker rm -f hardened`.

### 7.6 Why the socket is root: a demonstration

```bash
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock docker:cli docker ps
```

The container is an ordinary one that never asked for privileges, yet it lists the **host's** containers, because the socket connects it to the host's daemon. The same socket accepts `docker run` with any options. Describing the next step is enough: a request to start a container that bind-mounts the host root directory gives the caller read and write access to the host's files, including `/etc/shadow` and the SSH keys. That is what "root-equivalent" means. Do not mount the socket into containers that are not part of your trusted control plane.

### 7.7 Scan, then fix

```bash
trivy image --severity HIGH,CRITICAL --ignore-unfixed --quiet orders:slim
trivy image --quiet --scanners secret orders:slim
docker history --no-trunc orders:slim | grep -i password || echo "no secret in history"
```

The first command lists fixable high and critical vulnerabilities. If any appear, rebuild after pulling a fresh base (`docker build --pull -t orders:slim .`) and scan again; findings in OS packages often disappear because the base image has been updated. The second searches for exposed secrets. The third is the quick check for the `ENV` mistake of section 4.7. A good before-and-after note records: the Trivy version, the date, the commands, and the counts.

### 7.8 Build with a secret mount

```bash
printf 'registry=https://registry.npmjs.org/\n' > /tmp/npmrc-demo      # a harmless stand-in for a credentials file
docker build --progress=plain --secret id=npmrc,src=/tmp/npmrc-demo -t orders:secret -f - . <<'DOCKERFILE'
FROM node:22-slim
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc test -s /root/.npmrc && echo "secret was visible during the build"
DOCKERFILE
docker history --no-trunc orders:secret | grep -c npmrc-demo || true
```

```text
secret was visible during the build
0
```

The step could read the file, and the history contains no trace of it. The file existed only in the build step's private mount. (The `<<'DOCKERFILE'` here-document passes the Dockerfile on standard input; `-f -` tells Docker to read it from there.)

**Common errors.** `docker: Error response from daemon: ... exec: "sh": executable file not found` means you used `sh -c` on an image without a shell (distroless). `Error: EACCES: permission denied` after switching to non-root means a file or directory is owned by root (copy with `--chown`, or write to a tmpfs or volume). `Error: EROFS` means a path the application writes to needs a tmpfs or volume. `unknown flag: --pids-limit` in Compose means you wrote it under `docker run` syntax; in Compose it is `pids_limit`.

## 8. Hands-on lab

**C12-LAB18: Harden and scan the Brewbase images** (tier: local-containers, free, about 90 to 120 minutes). Full instructions: `labs/LAB18_Harden_And_Scan_The_Brewbase_Images/README.md`.

Summary: `setup.sh` creates a stand-in `orders-api` (dependency-free Node) with a deliberately weak Dockerfile (runs as root, `ENV DB_PASSWORD`) and a Compose file with no restrictions. You record a Trivy baseline, then harden the image (numeric non-root `USER`, no secret in the image) and the Compose file (`user`, `read_only` with a `tmpfs` at `/tmp`, `cap_drop: [ALL]`, `no-new-privileges`, memory, CPU and PID limits, the secret as a runtime file), and prove it. `check.sh` has two parts: **static checks** that parse the files and need no container engine, and **runtime checks** that start the stack and inspect what Docker applied, call the API, confirm that writing to the image filesystem fails, and run Trivy if it is installed.

Quick start (Bash, Linux, Docker Compose v2):

```bash
cd labs/LAB18_Harden_And_Scan_The_Brewbase_Images
bash setup.sh            # creates ~/c12-lab18
bash check.sh --static   # fails: ten static checks fail on the baseline
# edit ~/c12-lab18/Dockerfile and ~/c12-lab18/compose.yaml
bash check.sh            # static + runtime checks; non-zero until everything passes
```

`bash solution.sh` copies the hardened files; `bash cleanup.sh` removes the stack, the image and the folder. **Status:** the static checker was run and behaves as described (baseline fails, reference solution passes); the build, runtime and Trivy parts have not been run against a container engine.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `EACCES: permission denied` right after adding `USER` | Files copied by root, or a volume owned by root | `COPY --chown=UID:GID`; write to a tmpfs or a volume the UID can write |
| `EROFS: read-only file system` | The app writes to the image filesystem | Add `tmpfs` for `/tmp` and other scratch paths, or a volume for data |
| `Operation not permitted` at start after `cap_drop: ALL` | The entrypoint needs a capability (often `CHOWN`, `SETUID`, `SETGID`) | Remove the need at build time; if impossible, add back that one capability |
| `listen EACCES: permission denied 0.0.0.0:80` | Non-root process binding a low port | Listen on 8080 and publish `80:8080`, or add `NET_BIND_SERVICE` |
| Container killed, exit code 137 | Memory limit too low (or an external kill) | Check `docker inspect -f '{{.State.OOMKilled}}'`; measure with `docker stats`; raise the limit |
| `docker compose` ignores `mem_limit` or `pids_limit` | Wrong spelling or wrong level of the file | Use the exact Compose keys on the service; check with `docker compose config` |
| Secret still visible in `docker history` | A layer from an earlier build is still there | Rotate the secret; rebuild from scratch with `--no-cache`; push new tags |
| Trivy reports hundreds of findings | Big base image, no filters | Use a smaller base, `--severity HIGH,CRITICAL`, `--ignore-unfixed` |
| Scan is clean today, dirty next week | The database changed | Scan on a schedule and rebuild on a fresh base |
| `--privileged` "fixes" a permission problem | It disables the protections instead of solving the problem | Find the one capability or device needed and grant exactly that |

**Debugging the lab check.** `FAIL Dockerfile ends with a numeric non-root USER` means the last `USER` is a name or root: use `USER 10001:10001`. `FAIL stack builds and becomes ready` means the container exited or its health check failed: run `docker compose logs orders-api`; typical causes are `EROFS` (missing tmpfs) or `EACCES`. `FAIL runtime secret file is readable by the service` means the `secrets:` entries are missing or the secret file is not readable by UID 10001. `SKIP trivy is not installed` is not a failure, but the lab is incomplete until you run the scan yourself.

## 10. Best practices

- **Run as a non-root user with a numeric UID**, and make application code read-only to that user.
- **Drop all capabilities and add back by evidence**, one at a time, with a test after each.
- **Set `no-new-privileges`** on every container that does not need setuid behaviour.
- **Use a read-only root filesystem** with `tmpfs` and named volumes for the few paths that must be writable.
- **Set memory, CPU and PID limits** from measurements (`docker stats`), not from guesses.
- **Never mount the Docker socket and never use `--privileged`** in application containers; document any exception and the compensating controls.
- **Keep secrets out of images, `ENV` and `ARG`;** use build secret mounts and runtime secret files; rotate anything that leaked.
- **Scan every build and on a schedule;** gate on fixable high and critical findings; keep an owner, a reason and an expiry for each suppression.
- **Rebuild on fresh base images regularly** (`--pull`); updates are the cheapest vulnerability fix.
- **Do not disable seccomp, AppArmor or SELinux** to solve a permission problem; fix the cause.
- **Apply one control at a time** and keep the evidence (`docker inspect` output, scan results) with the change.
- **Do not build on retired tools** such as Docker Content Trust; plan for Cosign or Notation (C21).

## 11. Knowledge check

Answers are in `exercises/L18_answers.md`.

1. **(Multiple choice)** Why is `USER 10001` preferred to `USER app` in a Dockerfile? a) It is faster  b) A numeric UID can be checked as non-root before the container starts and does not depend on `/etc/passwd`  c) Names are not allowed  d) It makes the image smaller

2. **(Multiple choice)** A container started with `--cap-drop ALL` as root tries `chown nobody /tmp`. What happens? a) It succeeds  b) `Operation not permitted`  c) The container is removed  d) The kernel adds the capability back

3. **(Conceptual)** Explain the difference between a non-root container and a rootless engine, and which threat each one addresses.

4. **(Scenario)** A teammate adds `-v /var/run/docker.sock:/var/run/docker.sock` to a monitoring container "just to read stats". Explain, in terms of what the API allows, why this is root on the host, and give two safer alternatives.

5. **(Scenario)** After `read_only: true` the service fails with `EROFS: read-only file system, open '/app/tmp/session.db'`. What are two ways to fix it, and how do you choose between them?

6. **(Scenario)** A Trivy scan of an image shows 180 findings, 40 of them high or critical and 6 of those with a fixed version. Which findings do you act on first, what command makes the scan a pipeline gate for exactly those, and where do the rest go?

7. **(Conceptual)** List three ways a secret leaks from a container build or run, and give the safer replacement for each.

8. **(Calculation)** A service uses about 70 MB of memory in steady state and 95 MB at the peak, measured with `docker stats` over a day. Propose a memory limit with the reasoning, and say what exit code and `docker inspect` field confirm an out-of-memory kill. (State the headroom rule you used.)

9. **(Practical)** Write the `docker inspect` command (with a format string) that prints the user, the read-only flag, the dropped capabilities, the security options, the memory limit and the PID limit of a container named `orders`.

10. **(Conceptual)** Why does the course say Docker Content Trust should not be adopted for new work, and what replaces it?

## 12. Practical assignment

**Scenario.** Brewbase's security reviewer has flagged the `orders-api` container: it runs as root, has a password in its image, and has no limits. You must fix it and prove the fix with evidence the reviewer can check.

**Requirements.**

1. `~/c12-lab18/scans/before.txt` holds the Trivy scan of the baseline image (or the text `trivy not installed` plus the `docker history` check output) and `after.txt` holds the scan of the hardened image. Add one sentence about the difference.
2. The Dockerfile ends with a numeric non-root `USER` and contains no `ENV` or `ARG` that carries a secret.
3. `compose.yaml` sets `user`, `read_only: true` with `tmpfs` for `/tmp`, `cap_drop: [ALL]`, `no-new-privileges`, and memory, CPU and PID limits. It does not mount the Docker socket, and it does not use `privileged`.
4. The password reaches the service as a runtime secret file, and `/healthz` reports `"secret_loaded":true`.
5. The full flow still works: an order can be posted and read back.
6. `~/c12-lab18/EVIDENCE.md` includes the output of the `docker inspect` command from question 9 for the running container, and one paragraph explaining which control stops which step of the attack path in section 5.1. At most 250 words.
7. `bash check.sh` prints PASS for every check; if Trivy is installed there is no fixable critical finding.

Acceptance: the checks pass and the evidence file lets a reviewer verify each control without running anything. Hints: `exercises/L18_hints.md`. Reference solution: `exercises/L18_solution.md`.

## 13. Lesson summary

- A container is a process on a shared kernel, not a security boundary by default. Harden in three bands: image contents, runtime privileges, host access.
- Run as a numeric non-root user. Non-root is not rootless: rootless engines also protect the host from the daemon.
- Drop all capabilities and add back only what a test proves is needed; set `no-new-privileges`; keep the default seccomp and AppArmor or SELinux profiles.
- Use a read-only root filesystem with `tmpfs` or volumes for writable paths; set memory, CPU and PID limits from measurement.
- The Docker socket, `docker` group membership and `--privileged` are root on the host. Never use them for application containers.
- Keep secrets out of images, `ENV` and `ARG`; use build secret mounts and runtime secret files; rotate leaked secrets first.
- Scan with Trivy, filter to fixable high and critical findings, rebuild on fresh bases, and suppress only with a reason and an expiry.
- Docker Content Trust is being retired; signing is covered in C21. Use the CIS Benchmark and the OWASP cheat sheet as checklists.

**Next:** C12-L19 runs the same workloads rootless with Podman and manages them as systemd services with Quadlet.

## 14. Further learning

All optional.

- **OWASP Docker Security Cheat Sheet** (OWASP Foundation): a concise checklist covering the daemon socket, non-root users, capabilities, read-only filesystems, limits and secrets. https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html
- **Trivy documentation** (Aqua Security, open source): scanning images, filtering results, ignore files and CI integration. https://trivy.dev/
- **Docker documentation** (Docker Inc.): the security, `docker run` reference and Compose secrets pages. https://docs.docker.com/
