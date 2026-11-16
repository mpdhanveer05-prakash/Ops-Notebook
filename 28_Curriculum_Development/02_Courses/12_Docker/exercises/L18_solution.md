# C12-L18 Harden and scan the Brewbase images: reference solution and marking notes

`labs/LAB18_Harden_And_Scan_The_Brewbase_Images/solution.sh` copies the files below into the working folder. The static checker passes all 15 checks on them; the runtime and scan parts have not been run against a container engine yet.

## Dockerfile

```dockerfile
FROM node:22-slim
WORKDIR /app
COPY --chown=10001:10001 package.json server.js ./
USER 10001:10001
EXPOSE 3000
CMD ["node", "server.js"]
```

## compose.yaml (service fragment)

```yaml
    user: "10001:10001"
    read_only: true
    tmpfs: [/tmp]
    cap_drop: [ALL]
    security_opt: ["no-new-privileges:true"]
    mem_limit: 128m
    cpus: 0.5
    pids_limit: 100
    secrets: [db_password]
secrets:
  db_password:
    file: ./secrets/db_password.txt
```

The `healthcheck` and port mapping from the baseline stay. The memory, CPU and PID values are reasonable limits for a tiny stand-in service; in a real service they must come from `docker stats` measurements (see knowledge-check question 8).

## Expected evidence

`docker inspect` line: `user=10001:10001 ro=true cap_drop=[ALL] sec=[no-new-privileges:true] mem=134217728 pids=100` (128 MiB is 134217728 bytes). `/healthz` returns `{"status":"ok","uid":10001,"secret_loaded":true}`.

## Model EVIDENCE.md

The numeric non-root user removes the root starting point of band 1. `cap_drop: [ALL]` means a process that is taken over cannot open raw sockets, change file ownership or mount filesystems. `no-new-privileges` blocks escalation through setuid programs. The read-only root with a tmpfs at `/tmp` stops an attacker from dropping tools or modifying the code. Memory, CPU and PID limits keep a runaway or malicious process from starving the host. The password reaches the service as a runtime secret file, so it is absent from `docker history`. No Docker socket and no privileged mode means band 3 offers no shortcut to host root. A rootless engine would add a further barrier at the daemon.

## Marking notes (20 points)

- 5 points: static controls complete (non-root numeric `USER`, no secret in the image, all compose keys), each worth part of the points.
- 5 points: runtime proof: `docker inspect` output pasted, `/healthz` ok with `secret_loaded: true`, an order stored and read.
- 3 points: before and after scans saved (or the honest "trivy not installed" plus the history check) with one sentence on the difference.
- 4 points: `EVIDENCE.md` maps controls to attack-path steps correctly and stays under the word limit.
- 3 points: process: controls applied one at a time with the first error read (ask for the shell history or a short log), no use of `privileged`, socket mounts or security-module opt-outs.

Common deductions: `USER app` (a name instead of a number); the secret moved from the Dockerfile to `environment:` (still visible in `docker inspect`); `read_only` removed to "fix" `EROFS`; `cap_add: [ALL]`; limits copied from the example without a measurement rationale; claiming a clean scan without saying the date and tool version.

## Teaching notes

Learners often believe `cap_drop` is a replacement for a non-root user. It is not: a root process with no capabilities still owns its files and can read anything root can read in the container, which is why both are required. Another frequent confusion is "rootless" versus "non-root"; ask which threat each one stops.
