---
id: C12-L06
course: C12
module: C12-M2
title: Diagnosing containers that crash, exit or hang
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C12-L04, C12-L05]
environment: local-containers
cost: "Free. Public images only; no accounts and no paid services."
tools: ["Docker Engine with the Compose v2 plugin on Ubuntu 24.04 (VM, WSL2 or native)", "Bash", "curl", "sudo (for nsenter and dmesg)"]
diagrams: [C12-D07]
labs: [C12-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Diagnosing containers that crash, exit or hang

## 1. Lesson introduction

It is 16:40 on a Thursday. The Brewbase staging stack was healthy at lunch, and now the baristas' board shows no orders. You run `docker ps` and the `orders-api` container is simply not in the list. Somebody says "it keeps dying", somebody else says "restart it", and a third person pastes `docker run` again with a different flag, hoping. Ten minutes later three things have changed and nobody knows which one mattered.

A container that will not stay up is one of the most common problems in container work, and it is almost always solved the same way: stop guessing, look at the evidence in a fixed order, and let the evidence name the cause. The evidence is small. Docker records whether the container started, what the main process printed, how it ended (an exit code, a signal, an out-of-memory kill) and how many times it was restarted. Linux records the rest. This lesson teaches you to read that evidence quickly and correctly, including the awkward cases where the image has no shell to `exec` into.

In this lesson you will follow a **triage sequence** (`docker ps -a`, `docker logs`, `docker inspect`, `docker events`), decode the common **exit codes**, recognise an **OOM kill**, see how **restart policies** hide the first error, debug a **minimal image with no shell** using a tools container or `nsenter`, and finish with a short **incident note**. The lab gives you five broken containers and asks you to fix all of them from symptoms.

**The problem this lesson solves:** a container that exits or hangs gives few clues if you only look at "it is not running". A fixed triage order turns a vague failure into a specific cause in a few minutes, and writing it down stops the same failure from coming back.

## 2. Prerequisites

- C12-L04 and C12-L05: you can run, stop, remove and inspect containers, publish ports and use bind mounts and volumes.
- From C02: reading process states, signals (`kill`, `SIGTERM`, `SIGKILL`) and `/proc`; basic use of `sudo`.
- A Linux machine with Docker Engine. Without Docker you can still read the lesson and run the offline script in section 7, which uses a stand-in for the `docker` command.

**Self-check:**

1. What does `docker stop` send to the main process first, and what does it send if the process ignores it? (`SIGTERM`, then `SIGKILL` after the grace period, 10 seconds by default.)
2. What is the difference between a bind mount and a named volume? (A bind mount maps a host path into the container; a named volume is storage managed by Docker.)
3. What does PID 1 mean inside a container? (The first process of the container's PID namespace, started from the image's `ENTRYPOINT`/`CMD`. When it exits, the container stops.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply a repeatable triage sequence (`ps -a`, `logs`, `inspect` State, `events`) to a failing container.
2. Interpret common exit codes (0, 1, 125, 126, 127, 137, 139, 143) and the `OOMKilled` flag.
3. Debug minimal images that have no shell by sharing namespaces with a tools container or by using `nsenter` from the host.
4. Write a short incident note stating symptom, cause, fix and prevention.

## 4. Conceptual explanation

### 4.1 What "a container is down" can actually mean

A container is a normal Linux process (plus its namespaces and cgroup) started by the runtime. It is "up" while its **main process**, PID 1 inside the container, is alive. That gives a small number of ways to be "not working", and each leaves different evidence:

| Situation | `docker ps -a` shows | What it usually means |
|---|---|---|
| Never started | `Created`, or no container at all | The runtime could not start it: bad flag, bad mount, port already in use |
| Started and ended at once | `Exited (127) 2 seconds ago` | The command was not found or not executable, or the program crashed on start |
| Ran for a while, then ended | `Exited (137) 3 hours ago` | Killed from outside (OOM kill, `docker kill`) or crashed |
| Keeps restarting | `Restarting (1) 4 seconds ago` | A restart policy is relaunching a process that keeps failing |
| Up but not working | `Up 5 minutes (unhealthy)` or just `Up` | The process is alive but hung, deadlocked, waiting on a dependency, or its health check fails |

Notice the last row. A running container is not proof of a working service. "Hang" problems need different tools (network checks, thread dumps, strace) from "exit" problems, and you often need to look inside, which is the hard part when the image has no shell.

### 4.2 The triage order

Use the same order every time. Each step is cheap and each answers a different question.

1. **`docker ps -a`**: does the container exist, and in which state? The `STATUS` column carries the exit code and how long ago it ended.
2. **`docker logs --tail 50 NAME`**: what did the main process say before it ended? Most failures print their own reason: a missing config key, a refused connection, a permission error. Read the **first** error, not only the last line.
3. **`docker inspect NAME`** (the `State` block): how exactly did it end? `ExitCode`, `OOMKilled`, `Error`, `StartedAt`, `FinishedAt` and `RestartCount` are the facts the runtime recorded.
4. **`docker events`**: what happened around it, in time order? Events show `create`, `start`, `die`, `oom`, `health_status` and `kill` with timestamps, even for containers that were already removed.

The reason for this order is cost and signal. The first two take seconds and solve most problems. The third gives exact facts when the logs are empty. The fourth reconstructs a timeline when several things happened.

```mermaid
%% C12-D07 Container triage decision flow
%% Used in: C12-L06. Alt text: A decision flow for a failing container. It starts at docker ps -a, then reads logs, then inspects State and exit code, and branches by exit code into start-up errors (125, 126, 127), a resource kill (137 with OOMKilled), a crash (139 or 1), a graceful stop (143 or 0) and a restart loop, ending in a fix and an incident note.
flowchart TD
    A["docker ps -a<br/>Status: Exited, Restarting, Up (unhealthy)?"] --> B["docker logs --tail 50 NAME<br/>Is there an error message?"]
    B --> C["docker inspect -f State NAME<br/>ExitCode, OOMKilled, Error, RestartCount"]
    C --> D{"ExitCode?"}
    D -->|"125"| E["Daemon could not run it:<br/>bad docker run flag, bad mount"]
    D -->|"126"| F["Found but not executable:<br/>missing execute bit, directory, wrong format"]
    D -->|"127"| G["Command not found:<br/>wrong path, CRLF in shebang, missing shell"]
    D -->|"137"| H{"OOMKilled true?"}
    H -->|"yes"| I["Out of memory:<br/>raise --memory or fix the leak"]
    H -->|"no"| J["SIGKILL from outside:<br/>docker kill, stop timeout, host OOM"]
    D -->|"139"| K["Segmentation fault:<br/>bug or wrong libc or architecture"]
    D -->|"143"| L["SIGTERM received:<br/>normal stop, check who sent it"]
    D -->|"1 or other"| M["Application error:<br/>read the logs, config, permissions"]
    D -->|"0 but gone"| N["Process finished:<br/>PID 1 exited, not a long-running service"]
    C --> O{"RestartCount rising?"}
    O -->|"yes"| P["Restart loop hides the first error:<br/>docker logs from the first run, set restart no while debugging"]
    E --> Q["Fix, rebuild, rerun"]
    F --> Q
    G --> Q
    I --> Q
    J --> Q
    K --> Q
    L --> Q
    M --> Q
    N --> Q
    P --> Q
    Q --> R["Incident note:<br/>symptom, timeline, cause, fix, prevention"]
```

*Figure C12-D07. The triage flow: read the state, branch on the exit code, fix, and record the incident.*

How to read it:

1. Start at the top with `docker ps -a`; it tells you which branch of "not working" you are in.
2. Read the logs before anything else; an error message often makes the exit code redundant.
3. Inspect `State` to get the exit code and the `OOMKilled` flag; the diamond branches on the exit code.
4. Exit codes 125, 126 and 127 mean the process never really ran; 137 and 143 mean a signal ended it; 139 means the program crashed in native code.
5. A rising `RestartCount` is a separate side branch: the policy is hiding the first failure, so find the first run's logs.
6. Every branch ends in a fix and a short written incident note.

**Alt text:** a top-down decision flow from `docker ps -a` through logs and inspect to branches by exit code (125, 126, 127, 137 with an OOM test, 139, 143, 1, 0) and a restart-loop branch, all ending in a fix and an incident note.

### 4.3 Exit codes: reading how the process ended

Every process ends with a number between 0 and 255. By convention 0 means success and anything else means failure. Docker adds three codes of its own for starting a container, and the shell convention for deaths by signal is `128 + signal number`.

| Code | Meaning | Typical cause in a container |
|---|---|---|
| 0 | Finished successfully | PID 1 was a short task (a script that ended), not a server. The container is "healthy" for one second and then gone |
| 1 | Generic application error | Unhandled exception, bad configuration, permission denied, dependency unreachable. Read the logs |
| 125 | The Docker daemon itself failed to run the container | Invalid option to `docker run`, a bind source problem, a name conflict, a port already allocated |
| 126 | The command was found but could not be executed | No execute bit, the target is a directory, wrong file format |
| 127 | The command could not be found | Typo in `CMD`, binary not in the image, wrong `PATH`, or a script whose shebang interpreter does not exist (for example `/bin/sh\r` with a Windows line ending) |
| 137 | Killed by `SIGKILL` (128 + 9) | The kernel out-of-memory killer, `docker kill`, or `docker stop` after the 10-second grace period ran out |
| 139 | `SIGSEGV`, segmentation fault (128 + 11) | A crash in native code: a bug, or a binary linked for a different C library or architecture |
| 143 | Ended by `SIGTERM` (128 + 15) | The normal result of `docker stop` for a program that does not catch the signal and exits |

Two cautions. First, a code is the *program's* answer, so it is evidence and not proof: a wrapper script can exit with anything. Second, the runtime and the engine version can differ in which of 126, 127 or 255 they report for some start-up failures, so **read the message in the logs or in `State.Error`** and treat the code as a pointer. The 125 to 127 values for `docker run` are documented by Docker; the finer cases in section 4.6 are the ones to confirm on your own host.

Exit code 143 is not an error by itself: it is what you expect when a service without a signal handler is stopped. Exit code 137 after a stop that took about ten seconds means the process ignored `SIGTERM` and Docker had to kill it; that points at a PID 1 problem (lesson L07 covers exec form and signal handling), not at memory.

### 4.4 Out-of-memory kills

Every container can be given a memory limit with `--memory` (Compose: `mem_limit`, or `deploy.resources.limits.memory`). Docker turns that into the cgroup v2 file `memory.max` for the container's cgroup. If the processes in the cgroup try to use more than the limit and the kernel cannot reclaim enough, the kernel's **OOM killer** picks a process in that cgroup and sends it `SIGKILL`. That is why the result is exit code 137 and not a polite error message: the program never gets a chance to log anything.

Evidence that it was memory, from strongest to weakest:

- `docker inspect -f '{{.State.OOMKilled}}' NAME` prints `true`. Docker sets this when the kernel reports an OOM kill in the container's cgroup.
- The cgroup's own counter. On a host using cgroup v2 with the systemd driver the file is `/sys/fs/cgroup/system.slice/docker-<container-id>.scope/memory.events`, and it has a line `oom_kill N`. A non-zero count means the kernel killed something in that cgroup. The exact path depends on the cgroup driver, so locate it with `find /sys/fs/cgroup -name memory.events -path '*<short-id>*'`.
- The kernel log: `sudo dmesg -T | grep -i 'memory cgroup out of memory'` shows lines such as "Memory cgroup out of memory: Killed process ...". This also names the process that was chosen.
- `docker events` contains an `oom` event just before the `die` event.

Two subtleties explain most confusion. First, `OOMKilled` can be `true` while the container is still running: if the killed process was a child and not PID 1, the container survives, and you only notice that a worker disappeared. Second, `OOMKilled` can be `false` with exit code 137: the process may have been killed by `docker kill`, by a stop timeout, or by the **host-wide** OOM killer when the whole machine ran out of memory (the kernel log shows "Out of memory: Killed process" without "Memory cgroup" in that case). Resource limits get fuller treatment later in the course; here the aim is to recognise the symptom.

### 4.5 Restart policies and the vanishing first error

A restart policy (`--restart=on-failure:5`, `--restart=unless-stopped`, Compose `restart: always`) tells the daemon to start the container again when it exits. That is good for a transient failure and bad for a permanent one, because the container's status flips between `Restarting` and `Up`, the log fills with repeated copies of the same message, and the original cause scrolls away. The daemon also waits longer between restarts as failures repeat, so you may catch it "Up" for a second.

When you meet a restart loop:

1. Read `RestartCount` in `docker inspect` to see how many times it has happened.
2. Look at the **first** failure in the log (`docker logs NAME | head -30`), because later iterations may fail for a different reason.
3. Stop the loop while you debug (`docker update --restart=no NAME`, then `docker stop NAME`), so you can run the same image by hand with `docker run --rm -it --entrypoint sh IMAGE` and watch it fail once.

### 4.6 Start-up errors that look like bugs in your code

Three failures at the moment of `exec` account for a large share of "container exits immediately" problems. They are failures of the *file*, not of your program.

**Windows line endings (CRLF).** A shell script saved on Windows ends each line with two bytes, carriage return then line feed. The first line `#!/bin/sh` therefore ends in an invisible carriage return, so the kernel looks for an interpreter literally named `/bin/sh` followed by that character, which does not exist. The visible message is usually `exec /entrypoint.sh: no such file or directory` even though the file is plainly there. Confirm with `head -1 entrypoint.sh | od -c` (look for `\r`) or `file entrypoint.sh` (it says "with CRLF line terminators"). Fix it with `dos2unix` or `sed -i 's/\r$//'`, and prevent it with a `.gitattributes` rule (`*.sh text eol=lf`).

**Missing execute bit.** If the file is not marked executable the kernel refuses with "permission denied", which maps to exit code 126. It happens when a script was copied from a file system that does not store modes, or created with a normal editor. Fix with `chmod +x` in the repository, or `COPY --chmod=755` in the Dockerfile.

**Wrong architecture.** A binary built for `arm64` cannot run on an `amd64` kernel, and the reverse. The kernel returns "exec format error". It appears when you copy a compiled file built on a laptop with a different CPU into the image, or pull an image published for the other architecture. Check with `docker image inspect -f '{{.Os}}/{{.Architecture}}' IMAGE`, compare with `uname -m` on the host, and use `file ./binary` to see what the binary was built for. A host can sometimes run foreign binaries through QEMU emulation (lesson L09), in which case the error does not appear but the program runs slowly.

A fourth case belongs here because it looks the same: **a config file that is mounted as a directory.** With the short `-v /host/path:/container/path` syntax (and with Compose short syntax), Docker creates the host path as an empty *directory* if it does not exist. The program then tries to read a "file" that is a directory and fails with "Is a directory". The longer `--mount type=bind,src=...,dst=...` form refuses to start instead, which is easier to diagnose. Check the host side with `ls -ld`, and remember that the directory was probably created by Docker as root.

### 4.7 Debugging an image that has no shell

Production images are often minimal on purpose (distroless, chiseled, `scratch`). They have no `sh`, no `curl`, no `ps`, so `docker exec -it NAME sh` fails with "executable file not found". The container's problem is still an ordinary Linux process in ordinary namespaces, so you debug it by *sharing those namespaces* with a different process that has tools. There are three ways, from least to most privileged.

**1. A tools container that joins the target's namespaces.**

```bash
docker run --rm -it --pid container:orders --network container:orders nicolaka/netshoot
```

`--network container:orders` puts the new container in the same network namespace, so `ss -tlnp`, `curl localhost:3000` and `ip addr` show what the target sees. `--pid container:orders` shares the PID namespace, so `ps` lists the target's processes, and you can read its files through `/proc/<pid>/root/` when the tools container is allowed to (add `--cap-add SYS_PTRACE` if you get permission errors). The image `nicolaka/netshoot` is a public community image packed with network tools; any image that contains the tools you need works the same way. Nothing is changed in the target and no tool is installed in it.

**2. `nsenter` from the host.** `nsenter` runs a *host* program inside selected namespaces of a process. Get the container's PID as the host sees it, then enter its network namespace and use the host's own `ss` or `tcpdump`:

```bash
PID=$(docker inspect -f '{{.State.Pid}}' orders)
sudo nsenter -t "$PID" -n ss -tlnp
```

`-t` names the target process, `-n` selects its network namespace. Adding `-m` also enters its mount namespace, but then the host tools are no longer reachable by path, so use `-m` only with programs that exist inside the image. `nsenter` needs root on the host and works only on the machine where the container runs.

**3. `docker debug`.** Recent Docker CLI versions include a `docker debug` command that attaches a toolbox shell to a container, including one without a shell. Availability depends on your Docker edition and version (it has been offered as part of Docker Desktop subscriptions), so check `docker debug --help` and the Docker documentation for your setup; the first two methods work everywhere.

For images that do have a shell, `docker run --rm -it --entrypoint sh IMAGE` replaces the failing entrypoint with a shell so you can look around the image's file system.

### 4.8 Writing the incident note

When the fix is made, the knowledge lives in the head of whoever did it, until that person is on holiday. A short **incident note** keeps it. It answers five questions in plain language and takes ten minutes:

- **Symptom:** what did users or monitoring see, and when did it start and end?
- **Timeline:** key times and actions, in order, from the log and event times.
- **Cause:** the specific technical reason, with the evidence that proves it (a log line, an exit code, a `memory.events` count).
- **Fix:** what was changed to restore service.
- **Prevention:** what will stop it happening again (a health check, a lint rule, a limit, a test, a line in `.gitattributes`) and who owns it.

Write the cause as a fact you verified, not a guess. "The container was killed by the kernel because it exceeded its 32 MiB memory limit (`OOMKilled: true`, `oom_kill 1`)" is a cause. "Probably memory" is a hypothesis. Notes are blameless: they describe what the system allowed, not who typed the command.

## 5. Architecture and working principles

### 5.1 Where each piece of evidence comes from

Knowing where a fact is recorded tells you how far to trust it and where to look when the obvious place is empty.

| Evidence | Recorded by | Command | Survives container removal? |
|---|---|---|---|
| Container state, exit code, `OOMKilled`, restarts | `dockerd` (from containerd and runc reports) | `docker inspect` | No. It goes with the container (`docker rm`) |
| Main process output (stdout and stderr) | The container's logging driver (default `json-file`) | `docker logs` | No, with the default driver. A central log driver keeps it |
| Lifecycle events with timestamps | `dockerd` event stream | `docker events --since 30m` | No, only recent history is kept and the stream is live |
| Kernel OOM decisions | The Linux kernel | `dmesg`, `journalctl -k`, `memory.events` | Yes, until the kernel ring buffer wraps or the machine reboots |
| Process, network and mount view | The kernel namespaces | `nsenter`, `docker exec`, a tools container | Only while the container runs |

Two practical consequences follow. **Do not remove a failed container to "clean up" before you have collected the evidence**; `docker rm` deletes the state and the logs (with the default driver). Use `docker run` without `--rm` while you debug, so a failed container stays inspectable. And because `docker events` only streams what happens from now (plus a bounded history with `--since`), open `docker events` in a second terminal *before* you re-run a flaky container.

### 5.2 The restart loop in time order

A restart policy adds a loop around the container lifecycle. With `restart: always` and a process that fails at once, `docker events` shows a repeating pattern: `create` once, then `start`, `die`, `start`, `die` with growing gaps. The daemon applies a delay that doubles on each consecutive failure, starting small, so a log timeline looks bursty at first and sparse later. The delay is reset only once the container has stayed up for a while. The visible symptom in `docker ps` is a `STATUS` that alternates between `Restarting (1) N seconds ago` and `Up Less than a second`.

The troubleshooting rule: a restart policy is for *surviving* failures, never for *understanding* them. While debugging, remove the policy so each failure is a single, readable run.

### 5.3 Health checks: running is not the same as working

A health check is a command Docker runs inside the container at intervals (`HEALTHCHECK` in a Dockerfile, `healthcheck:` in Compose). The state moves from `starting` to `healthy` or `unhealthy`. `docker ps` shows `(healthy)` or `(unhealthy)` and `docker inspect` keeps the last few results, including each command's output, under `State.Health.Log`. An `Up (unhealthy)` container is a hang or dependency problem until proven otherwise, and the health log is the first thing to read. Be aware of two traps: a health check that runs a binary missing from the image reports unhealthy for the wrong reason (the lab shows this), and a health check does not restart a container by itself in plain Docker; it only changes the reported state.

## 6. Real-world engineering examples

All of these are illustrative scenarios, not measurements of real companies.

**Example 1: the Friday restart loop (scenario).** A Brewbase `orders-api` container was started with `--restart=always` and a config value that the new version requires but nobody had set. The log showed the same stack trace forty times; the team restarted the host, which changed nothing. The first log line said `missing required setting BAD_CONFIG_KEY`. The fix took one minute once someone read the first error; finding it took an hour because the loop had hidden it. Prevention: a start-up check that prints all missing settings at once, and `on-failure:3` instead of `always` in staging.

**Example 2: the exit code 137 that was not memory (scenario).** A worker exited with 137 at the same time every night. `OOMKilled` was `false`, `dmesg` was clean, and the container's memory was low. `docker events` showed a `kill` event followed by `die`, and a cron job on the host ran `docker kill` for a log-rotation script that matched the wrong container name. The exit code only said "SIGKILL"; the events stream named the sender. Prevention: name-exact filters and a comment in the cron job.

**Example 3: the image that worked on the laptop (scenario).** A developer on an `arm64` laptop built a small Go service and copied the binary into an `amd64` image. The container exited at once with "exec format error". Nothing was wrong with the program. `file service` showed the wrong architecture. Prevention: build inside the Dockerfile (multi-stage, covered in L08) or build for the right `--platform`, and fail the pipeline if the image architecture differs from the target.

**Example 4: debugging a chiseled image (scenario).** The Brewbase `inventory-api` image has no shell. Requests to it hung. `docker exec` failed, so the engineer ran `docker run --rm -it --network container:inventory nicolaka/netshoot` and used `ss -tlnp` to see that the service listened on `127.0.0.1:5000` only, so other containers could not reach it. The fix was the listen address, not the image. Prevention: a smoke test that calls the service from a second container, not only from inside.

## 7. Technical demonstration

All commands are for **Ubuntu 24.04 with Docker Engine**. Output blocks are **illustrative**: they show the shape of the output, not values captured on a specific machine, so your container IDs, times and counts will differ. The `triage.sh` script in the second half was tested here with a stand-in `docker` command, so its decision logic is checked, but it has not been run against a real daemon.

### 7.1 One failing container, end to end

Start a container that exits with a code you choose, and a second that is killed for memory:

```bash
docker run -d --name demo-exit alpine:3.20 sh -c 'echo "starting"; echo "config missing" >&2; exit 3'
docker run -d --name demo-oom --memory 32m python:3.12-alpine \
  python -c 'b = b"x" * (200 * 1024 * 1024); print("allocated")'
```

`-d` runs them in the background, `--name` gives stable names, `--memory 32m` sets the cgroup limit. The Python program tries to touch 200 MiB, which cannot fit in 32 MiB.

Step 1, see what exists:

```bash
docker ps -a --filter name=demo- --format 'table {{.Names}}\t{{.Status}}'
```

```text
NAMES        STATUS
demo-oom     Exited (137) 3 seconds ago
demo-exit    Exited (3) 4 seconds ago
```

Step 2, read the logs:

```bash
docker logs demo-exit
```

```text
starting
config missing
```

`demo-oom` prints nothing: the process was killed before it could.

Step 3, read the recorded state:

```bash
docker inspect -f 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}} restarts={{.RestartCount}} err={{.State.Error}}' demo-exit demo-oom
```

```text
exit=3 oom=false restarts=0 err=
exit=137 oom=true restarts=0 err=
```

`-f` selects fields with a Go template. The pair `137` and `OOMKilled=true` is the signature of a memory kill. For `demo-exit` the code 3 is whatever the script chose, and the log tells the story.

Step 4, confirm in the kernel (needs sudo):

```bash
sudo dmesg -T | grep -i 'memory cgroup out of memory' | tail -n 2
```

```text
[date and time] Memory cgroup out of memory: Killed process 12345 (python) total-vm:..., anon-rss:...
```

Step 5, the event timeline (run before the container is removed; history is bounded):

```bash
docker events --since 10m --until 0s --filter container=demo-oom
```

```text
[time] container create ... name=demo-oom
[time] container start ... name=demo-oom
[time] container oom ... name=demo-oom
[time] container die ... exitCode=137 name=demo-oom
```

Clean up when finished:

```bash
docker rm -f demo-exit demo-oom
```

### 7.2 A reusable first-look script

Save this as `triage.sh`. It runs the inspect step and prints a hint for the exit code, then the last log lines.

```bash
#!/usr/bin/env bash
# triage.sh CONTAINER: first-look triage of one container
set -u
name="${1:?usage: triage.sh CONTAINER}"
fmt='{{.State.Status}}|{{.State.ExitCode}}|{{.State.OOMKilled}}|{{.RestartCount}}|{{.State.Error}}'
IFS='|' read -r status code oom restarts err < <(docker inspect -f "$fmt" "$name")
echo "status=$status exit=$code oom=$oom restarts=$restarts"
[ -n "$err" ] && echo "daemon error: $err"
case "$code" in
  0)   hint="exited cleanly: PID 1 finished. Is it meant to be a long-running service?" ;;
  1)   hint="application error: read the logs (config, permissions, dependencies)" ;;
  125) hint="docker could not run it: check docker run flags, mounts, name and port conflicts" ;;
  126) hint="found but not executable: execute bit, directory, wrong file format" ;;
  127) hint="command not found: CMD path, PATH, or a shebang with CRLF" ;;
  137) if [ "$oom" = "true" ]; then hint="OOM kill: raise the memory limit or fix the leak"; else hint="SIGKILL: docker kill, stop timeout, or host OOM"; fi ;;
  139) hint="segmentation fault: native crash, wrong libc or architecture" ;;
  143) hint="SIGTERM: normal stop; check who sent it" ;;
  *)   hint="exit code $code: read the logs" ;;
esac
echo "hint: $hint"
if [ "$restarts" -gt 0 ]; then echo "note: restarted $restarts times; the first failure may differ from the latest"; fi
echo "--- last 20 log lines"
docker logs --tail 20 "$name" 2>&1
```

Run `bash triage.sh demo-oom` and you should see the first line `status=exited exit=137 oom=true restarts=0` followed by the OOM hint. With a stand-in `docker` that returned `exited|137|true|3|`, the script printed exactly: `status=exited exit=137 oom=true restarts=3`, `hint: OOM kill: raise the memory limit or fix the leak`, and the restart note. The key detail is `read` fed from process substitution (`< <(...)`) rather than a pipe, so the variables stay set in the current shell. The script only reads; it never changes a container.

### 7.3 Seeing inside a container that has no shell

```bash
docker run -d --name nosh -p 127.0.0.1:8081:80 nginx:1.27-alpine
docker run --rm --network container:nosh nicolaka/netshoot ss -tlnp
```

```text
State   Recv-Q  Send-Q  Local Address:Port  Peer Address:Port  Process
LISTEN  0       511     0.0.0.0:80          0.0.0.0:*
```

The second container ran `ss` in the first container's network namespace and listed what it listens on, without installing anything in `nosh`. The same view from the host:

```bash
PID=$(docker inspect -f '{{.State.Pid}}' nosh)
sudo nsenter -t "$PID" -n ss -tlnp
docker rm -f nosh
```

`nsenter` used the host's own `ss` inside the container's network namespace. Both views show the same listening socket, because both entered the same namespace.

## 8. Hands-on lab

**C12-LAB06: Break the machine: five containers that will not stay up** (tier: local-containers, free, about 90 to 120 minutes). Full instructions: `labs/LAB06_Break_The_Machine_Five_Containers_That_Will_Not_Stay_Up/README.md`.

Summary: `setup.sh` writes a Compose project with five services and starts it. Each service fails for a different reason: a missing binary, a CRLF entrypoint, an out-of-memory kill, a wrong-platform binary and a config file that is mounted as a directory. You diagnose each from the symptoms with the triage sequence, fix it, and write an incident note. `check.sh` fails after setup and passes when all five are fixed (running and healthy).

Quick start (Bash on Linux with Docker Engine):

```bash
cd labs/LAB06_Break_The_Machine_Five_Containers_That_Will_Not_Stay_Up
bash setup.sh        # writes ~/c12-lab06 and starts the five services (some will fail on purpose)
docker compose -f ~/c12-lab06/compose.yaml ps -a
# diagnose, fix, then:  docker compose -f ~/c12-lab06/compose.yaml up -d --build
bash check.sh        # PASS/FAIL lines; exits non-zero if anything fails
```

Try to diagnose before you read the project files; the point is to practise working from symptoms. `solution.sh` applies the reference fixes, and `cleanup.sh` removes everything. Without Docker, `setup.sh` writes the files and `check.sh` runs the static checks for the five fixes only.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `docker logs` is empty for an exited container | The process was killed before it printed (OOM kill), or failed at `exec` before the program started | Read `State.Error`, `OOMKilled` and the exit code; then `docker events` |
| `Exited (127)` and the script "is there" | CRLF line endings make the shebang interpreter unfindable, or `CMD` names a wrong path | `head -1 file \| od -c`, convert with `dos2unix`, check the path with `docker run --rm -it --entrypoint sh IMAGE` |
| `Exited (126)` | Missing execute bit, or the target is a directory | `chmod +x`, `COPY --chmod=755`, check the path type |
| `exec format error` | Binary built for another CPU architecture | `file` the binary, compare with `docker image inspect -f '{{.Architecture}}'`, rebuild for the right platform |
| Exit 137 and you blame memory | `OOMKilled` is false: it was `docker kill`, a stop timeout or a host-wide OOM | Check `OOMKilled`, `docker events` for `kill`, then the kernel log |
| Container keeps restarting and the log is a wall of repeats | A restart policy hides the first failure | `docker logs NAME \| head`, set `--restart=no` while debugging |
| `docker exec ... sh` says executable not found | The image has no shell | Use `--network container:NAME` plus a tools image, or `nsenter` |
| Config "file" fails with "Is a directory" | Docker created the missing bind-mount source as a directory | `ls -ld` the host path, remove the directory, create the file, or use `--mount` to fail loudly |
| `docker rm` removed the evidence | State and (default) logs are stored with the container | Keep failed containers until the note is written; use `--rm` only for throwaway runs |
| Health check says unhealthy but the service works | The check command is missing from the image or uses the wrong port | `docker inspect -f '{{json .State.Health}}' NAME` and run the check by hand |

**Debugging the lab check.** `FAIL <service>: status=exited health=none` means the container is still down; read its logs again and compare with the table above. After editing a Dockerfile or script you must rebuild (`docker compose up -d --build`); a plain restart reuses the old image.

## 10. Best practices

- **Triage in a fixed order** (`ps -a`, `logs`, `inspect`, `events`) and write down what each step showed.
- **Collect evidence before changing anything.** Do not remove the failed container, do not restart the host.
- **Read the first error, not the last.** Later lines are often consequences.
- **Treat the exit code as a pointer** and confirm with the message, the `State` block or the kernel log.
- **Use restart policies deliberately:** `on-failure` with a limit for services that may fail transiently, and none while debugging.
- **Set memory limits on purpose** and watch `OOMKilled`; a limit without monitoring turns into silent restarts.
- **Keep line endings under control** with `.gitattributes`, and set execute bits in the repository or with `COPY --chmod`.
- **Prefer `--mount` over `-v`** for bind mounts when you want a missing source to be an error.
- **Do not debug by installing tools into a production container.** Join its namespaces from a tools container instead.
- **Write the incident note while it is fresh**, and make "prevention" a concrete, owned action.

## 11. Knowledge check

Answers are in `exercises/L06_answers.md`.

1. **(Multiple choice)** A container shows `Exited (137)` and `OOMKilled: true`. Which statement is most accurate?
   a) The application called `exit(137)` on its own  b) The kernel killed a process in the container's cgroup for exceeding its memory limit  c) `docker stop` finished normally  d) The image is for the wrong architecture

2. **(Multiple choice)** Which exit code means "the command inside the container could not be found"?
   a) 1  b) 125  c) 127  d) 143

3. **(Conceptual)** Explain why `docker logs` can be empty for a container that was OOM-killed, and name two other pieces of evidence you would collect.

4. **(Scenario)** `docker ps` shows `orders` as `Restarting (1) 3 seconds ago`. The log shows the same error repeated many times. Describe, in order, what you do and why, including how you stop the restarts without destroying evidence.

5. **(Command reading)** What does this command do, and when would you use it?
   `docker run --rm -it --pid container:api --network container:api nicolaka/netshoot`

6. **(Scenario)** A container built on a Windows laptop exits at once with `exec /entrypoint.sh: no such file or directory`, although `ls` in the image shows the file. Give the most likely cause, how you confirm it with one command, and two ways to fix it permanently.

7. **(Predict the output)** You run `docker run -d --name t1 -v /srv/missing.conf:/etc/app.conf alpine:3.20 cat /etc/app.conf` on a host where `/srv/missing.conf` does not exist. What will `/srv/missing.conf` be afterwards, and what will `docker logs t1` most likely say?

8. **(Scenario)** A container is `Up (unhealthy)`. The health check is `CMD ["/app/tools/probe"]`. List the first three things you check.

9. **(Practical)** Write a three-line incident note (symptom, cause, prevention) for the case in question 1, using a 64 MiB limit and a service that needs about 90 MiB.

## 12. Practical assignment

**Scenario.** On a staging host five Brewbase helper containers will not stay up. The team lead wants them running and healthy by the end of the day and a written incident note so the same faults do not return. Complete **C12-LAB06**.

**Requirements.**

1. All five services in `~/c12-lab06/compose.yaml` are running and healthy, and `bash check.sh` prints PASS for every check.
2. For each service you recorded, in a file `incident.md`, the symptom as first seen, the evidence (the command you ran and the line or value that proved the cause), the cause, the fix and one prevention.
3. At least one fault was diagnosed using `docker inspect` (exit code or `OOMKilled`) and at least one using `docker events` or the kernel log.
4. One note describes how you would debug the same service if its image had no shell (name the method and the command).
5. `incident.md` is understandable by a colleague who did not do the lab: no unexplained abbreviations, and each cause is a verified fact, not a guess.

Acceptance: `check.sh` passes, and `incident.md` has five entries, each with all four parts. Hints: `exercises/L06_hints.md`. Reference solution: `exercises/L06_solution.md`.

## 13. Lesson summary

- A container is up while its PID 1 is alive; "exited", "restarting" and "up but unhealthy" are different problems with different evidence.
- Triage in order: `docker ps -a`, `docker logs`, `docker inspect` State, `docker events`. Do not remove the container before collecting evidence.
- Exit codes are pointers: 0 finished, 1 application error, 125 daemon failure, 126 not executable, 127 not found, 137 SIGKILL (OOM when `OOMKilled` is true), 139 segfault, 143 SIGTERM.
- Memory limits become cgroup `memory.max`; an OOM kill leaves `OOMKilled`, `oom_kill` in `memory.events` and a kernel log line.
- Restart policies hide the first error; read the first failure and remove the policy while debugging.
- Start-up failures of the file (CRLF, missing execute bit, wrong architecture, config mounted as a directory) look like application bugs but are not.
- Images without a shell are debugged by sharing namespaces with a tools container or with `nsenter`, not by installing tools in them.
- A good incident note states symptom, timeline, verified cause, fix and an owned prevention.

**Next:** C12-L07 starts the build module: writing Dockerfiles that avoid several of these failures from the start (exec form, non-root user, health check, ignore file).

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the reference for `docker run` exit codes, `docker inspect`, `docker events` and restart policies. https://docs.docker.com/
- **OWASP Docker Security Cheat Sheet** (OWASP Foundation): resource limits and least-privilege settings that interact with the faults in this lesson. https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html
- **iximiuz Labs** (Ivan Velichko): hands-on container and Linux playgrounds; a free tier with limits, registration required. https://labs.iximiuz.com/
- **DevOps Directive Docker Course** (Sid Palas): a free project-based course with a debugging section. https://github.com/sidpalas/devops-directive-docker-course
