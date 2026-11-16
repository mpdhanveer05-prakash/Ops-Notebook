# C12-LAB01 Install a container engine and run your first services

> Lesson: [C12-L01 The packaging problem and your first containers](../../lessons/L01_The_Packaging_Problem_And_Your_First_Containers.md) · Tier: `local-vm` · Cost: free · About 45 to 60 minutes · Status: draft

## Objective

Install Docker Engine with the Compose v2 and Buildx plugins on Ubuntu 24.04, run an NGINX container on a published port, find its main process on the host, record the facts in an evidence file, write a short recommendation, and clean up.

## Environment and cost

An Ubuntu 24.04 machine you may change (VM, WSL2 with systemd, or a spare host) with `sudo` and internet access to `download.docker.com` and Docker Hub. Free. Use a throwaway machine: you will install packages and (optionally) add yourself to the `docker` group, which is root-equivalent.

**Honest status:** the scripts were syntax-checked with `bash -n` and ShellCheck, and `files/validate_evidence.py` was run offline against a sample evidence file. The install, `docker run` and live-service parts have **not** been executed by the author on a Docker Engine host. If a command behaves differently on your machine, treat that as a finding and report it.

## Prerequisites

C12-L01 read; C02-L09 and C02-L10 (processes, services); C04-L11 (ports).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS | reference platform |
| Docker Engine, Buildx, Compose v2 | current stable from Docker's apt repository | record the versions in `evidence.txt` |
| curl, ps | the versions in Ubuntu 24.04 | HTTP test and process inspection |
| Python 3 | any | only used by `check.sh` to validate the evidence format |

## What you will build (sketch)

```text
curl -> host:8080 --(published port)--> container c12-lab01-web : nginx :80
host ps tree:  containerd-shim-runc-v2 -> nginx: master -> nginx: worker
```

## Steps

1. **Prepare.** From the lab folder run `bash setup.sh`. It reports whether `docker` exists and creates `~/c12-lab01/evidence.txt` (a template). Set `LAB_PORT=8081` first if port 8080 is busy.
2. **Install Docker Engine (skip if present).** Run `bash files/install_docker_ubuntu.sh`, or type the commands from lesson section 5.3 yourself. Verify:
   ```bash
   docker --version
   docker compose version
   docker buildx version
   ```
   Expected: three version lines; the compose line contains `v2.`. If you see `permission denied` on the socket, use `sudo docker` or read lesson section 5.2 before adding yourself to the group.
3. **Run the first container.**
   ```bash
   docker run hello-world
   docker run -d --name c12-lab01-web -p 8080:80 nginx
   curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080
   ```
   Expected: the hello message, then a container ID, then `200`.
4. **Find the container from the host.**
   ```bash
   PID=$(docker inspect --format '{{.State.Pid}}' c12-lab01-web)
   PARENT=$(ps -o ppid= -p "$PID" | tr -d ' ')
   ps -o comm= -p "$PID"        # expect nginx
   ps -o comm= -p "$PARENT"     # expect containerd-shim-runc-v2 (name may be shortened to 15 characters by ps)
   ps -ef --forest | grep -B2 -A3 'nginx: master'
   ```
5. **Fill in `~/c12-lab01/evidence.txt`.** One `key=value` per line: `docker_version`, `compose_version`, `buildx_version`, `http_status`, `container_pid`, `container_comm`, `parent_comm`, and `group_answer` (two or three sentences, on one line, explaining why `docker` group membership is root-equivalent).
6. **Write `~/c12-lab01/recommendation.md`** (120 to 200 words): when Brewbase should use containers and when VMs, with one concrete Brewbase example each and one risk of containers.
7. **Check your work** while the container is still running: `bash check.sh`.
8. **Stop and remove.** `docker stop c12-lab01-web && docker rm c12-lab01-web`, or `bash cleanup.sh`. Then `bash check.sh --cleaned`.

Note on `ps -o comm=`: the kernel limits process names to 15 characters, so the shim appears as `containerd-shim`. The check accepts any name containing `containerd-shim`.

## Validation

`bash check.sh` checks that the Docker client, Compose and Buildx work; validates the format of `evidence.txt` with `files/validate_evidence.py` (versions, HTTP status 200, a numeric PID, `nginx` as the process name, a containerd shim as parent, a group answer of at least 15 words); while `c12-lab01-web` is running it also curls the port and compares your recorded PID with the live one; and it checks the word count of `recommendation.md`. It never judges the content of your recommendation: compare with the rubric in `exercises/L01_solution.md`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `permission denied ... docker.sock` | not root, not in the group | `sudo docker ...` or `newgrp docker` |
| `port is already allocated` | host port 8080 busy | `LAB_PORT=8081` and `-p 8081:80` |
| `http_status` is not 200 | container still starting or crashed | `docker logs c12-lab01-web`; retry |
| `container_pid` mismatch | you recorded the PID of an earlier container | re-run step 4 on the current container |
| `Unable to locate package docker-ce` | repository line wrong or no `apt-get update` | re-run the install script |
| check says docker not usable | daemon stopped | `sudo systemctl start docker` |

## Cleanup

`bash cleanup.sh` removes only containers whose names start with `c12-lab01-` and the working folder. It does not touch other containers or images. Remove the downloaded images yourself if you want (`docker image rm nginx hello-world`).

## Stretch goals

- Run a second NGINX container on another port and show both parent shims in the process tree.
- Run `docker run --rm alpine cat /etc/os-release` and explain why the container reports Alpine while the host runs Ubuntu.
- Time `docker run --rm alpine true` three times and compare with the boot time of your VM; report your own measurements.
