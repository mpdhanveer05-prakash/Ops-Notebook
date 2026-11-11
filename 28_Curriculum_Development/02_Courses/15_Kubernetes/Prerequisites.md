# C15 Kubernetes Engineering: Prerequisites

> Draft · 2026-11-11

## Required knowledge

| You need to be able to... | Why C15 needs it | Taught in |
|---|---|---|
| Explain how namespaces and cgroups make a container | Pods, resource limits, QoS (L04, L07) | C12-L02 |
| Describe Docker, containerd, runc and OCI images | Node components and the CRI (L02) | C12-L03 |
| Read image references, tags and digests | Image pulls and pinning (L04, L27) | C12-L05 |
| Diagnose a crashing container from exit codes and logs | CrashLoopBackOff and OOMKilled (L07, L27) | C12-L06 |
| Write multi-stage Dockerfiles that run as non-root | Every Brewbase lab; restricted Pod Security (L21) | C12-L07, C12-L08, C12-L18 |
| Explain container networking, port publishing and embedded DNS | Services and CNI (L09, L10) | C12-L11 |
| Use volumes and explain UID/GID ownership on mounts | PVCs and fsGroup (L13, L15) | C12-L12 |
| Run a multi-service app with Compose | Brewbase moves from Compose to Kubernetes (L01, L05) | C12-L13 |
| Push and pull images from a registry with authentication | Private pulls and imagePullSecrets (L27) | C12-L16 |
| Explain where single-host Compose stops being enough | Motivation for orchestration (L01) | C12-L20 |
| Explain IP addressing, subnets, DNS, TCP/UDP, NAT, load balancing, TLS | Services, CNI, Gateway API, cert-manager (M3) | C04 |
| Use systemd, journalctl, packages and SSH on Linux | kubeadm nodes and node troubleshooting (L28, M10) | C02 |

## Recommended knowledge

| Helpful | Where it helps | Taught in |
|---|---|---|
| YAML syntax and `jq`/`yq` | Every manifest; kubectl JSONPath (L03) | C06-L14, C06-L15 |
| Git branching and pull requests | GitOps and PR promotion (M9) | C09-L09, C09-L10 |
| CI/CD and deployment strategies | Deployer identities and canaries (L20, L31) | C11-L19, C11-L23 |
| Go basics | Kubebuilder controller (L32); a read-along path is provided | C08 |
| Cloud fundamentals (shared responsibility, regions, IAM) | Managed Kubernetes comparison (L36) | C16-L02, C16-L16 |

## Self-assessment (10 questions)

1. Which Linux kernel feature limits how much memory a container may use?
2. A container exits with code 137 and `OOMKilled: true`. What happened?
3. Why does a container started with `CMD sh -c "node server.js"` take 10 seconds to stop?
4. What is the difference between `nginx:1.27` and `nginx@sha256:...`?
5. On a user-defined Docker network, how does container `api` reach container `db`?
6. A non-root container cannot write to a bind-mounted directory. Name the likely cause.
7. What does a load balancer do that DNS round-robin does not?
8. Given `10.244.1.0/24`, how many usable host addresses are there?
9. Which command shows the last 50 log lines of a systemd unit called `kubelet`?
10. In YAML, what is wrong with a key whose value is written as `enabled: yes` if the program expects a string?

### Answer key

1. cgroups (memory controller; `memory.max` in cgroup v2).
2. The kernel killed it (SIGKILL, 128+9) for exceeding its memory limit.
3. The shell is PID 1 and does not forward SIGTERM to Node.js, so Docker waits for the grace period, then sends SIGKILL.
4. A tag is a mutable name; a digest identifies exact, immutable content.
5. By name (`db`) through Docker's embedded DNS server.
6. The directory's owner UID/GID does not match the container's user (or SELinux labelling on RHEL-family hosts).
7. It health-checks backends and stops sending traffic to failed ones (and can balance per connection or request).
8. 254.
9. `journalctl -u kubelet -n 50`.
10. YAML 1.1 parsers may read `yes` as a boolean `true`; quote it (`"yes"`).

**Scoring:**
- **8-10 correct:** start C15.
- **5-7 correct:** start C15 after reviewing the C12 lessons for the questions you missed (Q1-Q6) or C04/C02 (Q7-Q9).
- **Fewer than 5 correct:** complete C12 first (and C04 if you missed Q7-Q8).

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | 16 GB RAM recommended (8 GB minimum with single-node clusters), 4+ CPU cores, 40 GB free disk |
| Container engine | Docker Engine or Podman (from C12); Docker Desktop alternatives are fine |
| Kubernetes tools | kind (current release), kubectl matching the cluster minor, Helm 4, k9s or Headlamp |
| Add-on CLIs (installed in lessons) | cilium or calicoctl, flux, argocd, kubectl-argo-rollouts, kubebuilder, sops, age, kubeconform |
| VMs | Three Ubuntu Server 24.04 VMs for module 10 (Multipass, VirtualBox or Hyper-V) |
| Accounts | Free GitHub account or a local Git server container |
| Cost | Free; one optional paid stretch in L36 (about USD 3-5, deleted the same day) |

## Skip guidance for experienced learners

Pass a module's test-out check without notes to skip it. Always read the "What changed" notes, even when skipping.

| Module | Test-out check | If you pass |
|---|---|---|
| M1 How Kubernetes thinks | Explain the path from `kubectl apply` to a running container naming every component; answer the LAB03 query tasks | Skip M1 |
| M2 Running workloads | Pass C15-SV1 and fix LAB07 in under 30 minutes | Skip M2 |
| M3 Networking | Complete LAB11 and LAB12 in under 75 minutes total | Skip L09 and L11; still do L10 if you have never traced CNI traffic |
| M4 Storage | Complete LAB15 in under 40 minutes, including the namespace restore | Skip M4 |
| M5 Packaging | Show a Helm chart you wrote with a values schema and tests; fix LAB19 | Skip L16-L17; do L18 if your chart lacks schema/tests |
| M6 Security | Pass C15-SV2 | Skip M6 |
| M7 Scheduling and scaling | Fix LAB23 in under 30 minutes and explain HPA behaviour policies | Skip L23-L24; do L25 |
| M8 Observability and troubleshooting | Pass C15-SV3 | Skip L27; still do the LAB28 game day |
| M9 GitOps | Pass C15-SV4 | Skip M9 |
| M10 Extending and administering | Pass C15-SV5 | Skip L33-L35; do L32 if you have not written a controller |
| M11 Production | No test-out: L36 and L37 integrate the course | – |

Learners who skip modules still need the module's lab outputs where later labs build on them (the Brewbase chart
from LAB18 and the GitOps repository from LAB29).
