# C11 CI/CD Engineering: Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in | Needed from |
|---|---|---|
| Branch, commit, merge, rebase, resolve conflicts and push | C09 (everyday workflow, branching, merging) | C11-L02 |
| Open and review pull requests; use protected branches | C09 (pull requests, repository management) | C11-L03 |
| Tag releases and apply semantic versioning | C09 (tags, releases, semver) | C11-L04, C11-L20 |
| Explain CI vs continuous delivery vs continuous deployment, and deployment vs release | C10-L06 | C11-L01 |
| Explain the DORA metrics and their data sources | C10-L09 | C11-L28 |
| Write a Dockerfile for a Node.js service | C12-L07 | C11-L04 |
| Use multi-stage builds and Buildx | C12-L08, C12-L09 | C11-L04, C11-L16 |
| Run a multi-service application with Compose v2 | C12-L13, C12-L14 | C11-L05, C11-L11 |
| Tag and push images, and explain digests and pull limits | C12-L05, C12-L16 | C11-L04, C11-L06 |

C09 does not have a published syllabus yet, so its lesson IDs will be added later. C12 is not a course-level requirement (it is recommended in `courses.yaml`), but the lessons above list C12 lessons as prerequisites from module 2 onwards.

## Recommended prior knowledge

| Helpful to know | Taught in | Used in |
|---|---|---|
| Bash scripting: variables, quoting, exit codes, `set -euo pipefail` | C06 | Every pipeline script; C11-L10 |
| YAML syntax and its traps | C06 (YAML/JSON primer) | Every lesson; C11-L10 |
| Python testing with pytest and dependency locking | C05-L16, C05-L17 | C11-L09 |
| Webhook receivers | C05-L14 | C11-L13 notifications |
| Reverse proxies and load balancing with NGINX; HTTP and TLS | C04 | C11-L21 to C11-L24 |
| Linux services, systemd and SSH | C02 | C11-L13, C11-L17 |
| Prometheus queries | C25-L03, C25-L04 | C11-L23, C11-L28 (a pre-configured setup is provided) |

## Self-assessment

Answer without looking anything up. The answer key is below.

1. You are on `feature/x` and `main` has moved on. Name two ways to bring `main`'s changes into your branch and one trade-off between them.
2. What is the difference between `git tag v1.2.0` and `git tag -a v1.2.0 -m "..."`, and which should a release use?
3. Explain continuous delivery in one sentence, and how it differs from continuous deployment.
4. What is the difference between an image tag and an image digest? Which one should a production deployment use, and why?
5. What does a multi-stage Dockerfile achieve?
6. In `docker compose up -d`, how does one service reach another by name?
7. What does `set -euo pipefail` change about a Bash script?
8. What is wrong with this YAML? `steps:` followed on the next line by `- run: echo "Deploying: $ENV"`, indented with a tab.
9. A script prints a secret with `echo $TOKEN` "just for debugging". Why is this a problem even if the CI tool masks secrets?
10. What does HTTP status 401 from a package registry usually mean, and how is it different from 403?

### Answer key

1. `git merge main` (keeps history, adds a merge commit) or `git rebase main` (linear history, but rewrites your commits, so avoid it on shared branches).
2. The first is a lightweight tag (just a pointer); the second is an annotated tag with author, date and message. Releases should use annotated (ideally signed) tags.
3. Continuous delivery keeps every change in a releasable state and makes release a push-button decision; continuous deployment releases every passing change to production automatically, with no human decision.
4. A tag is a mutable, human-readable name; a digest is the content hash of an exact image. Production should use the digest (or an immutable tag), so that what runs is exactly what was tested, and rollback is reliable.
5. It separates build-time tooling from the runtime image, so the final image is smaller and has fewer vulnerabilities.
6. Through Compose's default network, where each service name resolves via the embedded DNS.
7. `-e`: exit on a failing command; `-u`: error on unset variables; `-o pipefail`: a pipeline fails if any command in it fails, not just the last.
8. YAML does not allow tabs for indentation. Also, a value that contains `: ` (as here, after "Deploying") is safest quoted.
9. Masking is best-effort. Transformed values (base64, substrings, JSON) are not masked; logs can be downloaded or forwarded; and debug output becomes a habit that leaks in other tools.
10. 401: not authenticated (missing, wrong or expired credentials). 403: authenticated, but not allowed to do this action.

### What your score means

- **Questions 1-3 (Git and C10).** If you got fewer than 2 right, take **C09** and/or **C10** first. C11-L01 assumes the C10 vocabulary.
- **Questions 4-6 (containers).** If you got fewer than 2 right, you can start module 1, but take **C12** (at least C12-L05 to C12-L16) before module 2 (C11-L04).
- **Questions 7-8 (Bash and YAML).** If you missed both, study the **C06** scripting and YAML primer lessons alongside module 1. Pipelines are mostly YAML and shell.
- **Questions 9-10** preview C11-L19 and C11-L07. You are not expected to know them.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | 16 GB RAM recommended (8 GB minimum: run one stack at a time), 4+ CPU cores, 60 GB free disk. The Jenkins + Gitea + Nexus stack needs about 6 GB RAM; each Ubuntu VM needs 1-2 GB |
| Operating system | Ubuntu 24.04 LTS host, or Windows 11 with WSL2, or macOS (VM labs use Multipass or UTM) |
| Containers | Docker Engine (or Docker Desktop alternative) or Podman, with Compose v2 |
| VMs | Multipass, VirtualBox, Hyper-V or UTM for two or three Ubuntu 24.04 VMs (C11-LAB13, C11-LAB17, C11-LAB18, C11-LAB28) |
| Toolchains | Git, Node.js LTS, .NET LTS SDK, Python 3.12+, `jq`, `actionlint`, `k6` |
| Local services (run in containers; images pinned per lab) | Jenkins LTS (`jdk21`), Gitea, Nexus Repository Community Edition, OpenBao, NGINX, Prometheus, flagd |
| Accounts (all free, no card required for the plans used) | GitHub (public repositories), GitLab.com Free, Bitbucket Cloud Free, Azure DevOps Services (free organisation). Optional: an AWS account for the OIDC stretch (IAM only, no charge) |
| Cost | Free. Each lab states the free-tier limits it relies on; self-hosted runners and agents avoid hosted-minute quotas |

## Skip guidance for experienced learners

| If you can already... | You may skip | Prove it by |
|---|---|---|
| Build GitHub Actions CI with caching, matrices, service containers and required checks | C11-M1 (C11-L01 to C11-L03) | Completing C11-LAB03 in under 90 minutes |
| Build and publish images from CI and run an artifact repository | C11-L04 to C11-L06 | Passing C11-SV1 |
| Administer Jenkins with JCasC and shared libraries | C11-L11 to C11-L13 | Passing C11-SV2 (still do C11-LAB14, the operations troubleshooting lab) |
| Write multi-stage Azure Pipelines with environments and approvals | C11-L15, C11-L17 | Completing C11-LAB17 in under 2 hours |
| Use OIDC federation from CI and harden workflows | C11-L19, C11-L25 | Passing C11-SV5 |

Do not skip: C11-L18 (promotion by digest and self-hosted runner safety), module 7 (deployment strategies) or C11-L28 and C11-L29. These are where most experienced engineers still find gaps, and they feed directly into project P07.
