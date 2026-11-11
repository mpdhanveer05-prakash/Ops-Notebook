# C12 Docker and Containerization: Prerequisites

> Draft · 2026-11-11

## Required knowledge

| You need to be able to... | Why C12 needs it | Taught in |
|---|---|---|
| Use a Linux shell: navigate, edit files, pipes, redirection | Every lab is in a terminal | C02-L03, C02-L05 |
| Manage processes and signals (`ps`, `kill`, `top`) | PID 1, `docker stop`, exit codes (L04, L06) | C02-L10 |
| Read and change ownership and permissions | Non-root images, bind mounts, volumes (L07, L12, L19) | C02-L07, C02-L08 |
| Manage services with `systemctl` and read `journalctl` | Docker daemon, Quadlet units (L01, L19, L20) | C02-L11, C02-L12 |
| Install packages with `apt`/`dnf` | Installing Docker, Podman, Trivy | C02-L09 |
| Explain IP addresses, ports, TCP vs UDP | Port publishing, service-to-service traffic (L11) | C04-L04, C04-L11 |
| Explain DNS resolution and use `dig`/`nslookup` | Embedded DNS, service discovery (L11, L15) | C04-L12 |
| Explain NAT and what a bridge/switch does | Bridge networks and published-port NAT (L11) | C04-L03, C04-L09 |
| Use `curl` against an HTTP endpoint and read status codes | Health checks and validation in every lab | C04-L14 |

Lesson IDs refer to the C02 and C04 syllabuses (draft, 2026-11-11).

## Recommended knowledge

| Helpful | Where it helps | Taught in |
|---|---|---|
| Git: clone, commit, branch, `.gitattributes` | Lab repositories; CRLF issues (L10) | C09 (Git) |
| Bash scripting and `jq` | Reading `docker inspect` output, validation scripts | C06 (Bash) |
| YAML syntax | `compose.yaml` (L13-L15) | C06 (YAML primer) |
| Basic Node.js or .NET project layout | Reading the Brewbase services you containerise | Not required: labs explain the files you need |

## Self-assessment (10 questions)

Answer without looking anything up.

1. Which command shows all processes on a Linux system with their parent process?
2. A file is `-rw-r----- root:app config.ini`. Can user `web` (not in group `app`) read it?
3. What signal does `kill <pid>` send by default, and how is it different from `kill -9`?
4. What does `systemctl enable` do that `systemctl start` does not?
5. What is the difference between `127.0.0.1:8080` and `0.0.0.0:8080` when a server listens on them?
6. Which DNS record type maps a name to an IPv4 address?
7. A home router translates many private addresses to one public address. What is this called?
8. Which command shows which process is listening on TCP port 5432?
9. What does `curl -i http://localhost:3000/healthz` print that `curl` without `-i` does not?
10. In a shell, what does `cmd1 | cmd2` do?

### Answer key

1. `ps -ef --forest` (or `ps -ejH`, `pstree -p`).
2. No. Others have no permissions, and `web` is neither the owner nor in the group.
3. SIGTERM (15), which a process can catch to shut down cleanly; `-9` is SIGKILL, which cannot be caught.
4. It makes the unit start automatically at boot (creates the wanted-by links); `start` only starts it now.
5. `127.0.0.1` accepts connections only from the same host; `0.0.0.0` accepts them on all interfaces.
6. An `A` record (`AAAA` for IPv6).
7. NAT (specifically source NAT / masquerading, often called PAT).
8. `ss -ltnp` (or `sudo lsof -i :5432`).
9. The HTTP response status line and headers.
10. Sends the standard output of `cmd1` to the standard input of `cmd2`.

**Scoring:**
- **8-10 correct:** start C12.
- **5-7 correct:** start C12, but first review the C02 lessons on processes and permissions or the C04 lessons on
  DNS and NAT for the questions you missed.
- **Fewer than 5 correct:** take C02 (questions 1-4, 8, 10) and/or C04 (questions 5-7, 9) first.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | 8 GB RAM minimum (16 GB recommended), 4 CPU cores, 40 GB free disk; x86-64 or ARM64 (Apple silicon is fine) |
| Virtualisation | VirtualBox, Hyper-V, UTM or Multipass for an Ubuntu Server 24.04 LTS VM; a Rocky Linux 9 VM for module 7 |
| Windows users | WSL2 with Ubuntu 24.04 works for modules 2-6; use a VM for L02 (namespaces) and module 7 |
| Container engine | A current Docker Engine with Compose v2 and Buildx plugins; Podman 5.x for L19 |
| Tools | Trivy, dive, jq, curl, git (installed during the course) |
| Accounts | Free Docker Hub or GitHub account (registry lab only) |
| Cost | Free |

## Skip guidance for experienced learners

You can test out of a module by passing its checkpoint without notes. If you pass, skim the "What changed" notes
and move on.

| Module | Test-out check | If you pass |
|---|---|---|
| M1 What a container really is | Explain, with commands, how to create a PID and network namespace and set a memory limit with cgroup v2; name what containerd-shim does | Skip L01; still do LAB02 if you have never done it by hand |
| M2 Running and inspecting containers | Complete C12-LAB06 (five failing containers) in under 40 minutes | Skip M2 |
| M3 Building images | Pass C12-SV1 | Skip L07-L08; do L09 (Buildx/bake) and LAB10 |
| M4 Networking and data | Complete LAB11 in under 30 minutes and explain why default-bridge containers cannot resolve each other by name | Skip M4 |
| M5 Compose | Write a health-gated Compose file for a 3-service app with a profile and an override file in 30 minutes | Skip L13-L14; always do LAB15 |
| M6 Shipping images | Pass C12-SV3 | Skip L17-L18; do L16 if you have not configured a pull-through cache |
| M7 Beyond Docker | Run a rootless Podman container as a Quadlet user service that survives reboot | Skip L19; do L20 |

Learners coming from Kubernetes who already pass C12-SV1 and C12-SV2 may go straight to C15, but should still do
C12-L02 and C12-L18, which C15 lessons refer to.
