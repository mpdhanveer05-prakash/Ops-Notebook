# 07 - Containers

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Containers package applications with their dependencies and are the unit of deployment for Kubernetes and most cloud platforms. Learn Docker deeply, understand what a container really is (namespaces, cgroups), and build small, secure images.

## Important concepts

- Containers vs virtual machines; namespaces and cgroups
- Images, layers, registries and tags
- Dockerfile instructions; multi-stage builds; .dockerignore
- Container networking (bridge, host, port publishing) and volumes
- Docker Compose for multi-service apps
- Image optimisation and minimal base images
- Container security: non-root, capabilities, read-only FS, scanning
- Podman and rootless containers
- Debugging containers (logs, exec, inspect)

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M07-010 | [Docker Tutorial for Beginners: Full Course (TechWorld with Nana)](https://www.youtube.com/watch?v=3c-iBn73dDE) | Video Course | Beginner | Combined | Free | Stage 2 | Clear, highly rated free video course from one of the most popular DevOps educators |
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | Tutorial / Guide | Beginner | Practical | Free | Stage 2 | Official hands-on path that takes beginners from first container to a multi-service application |
| M07-001 | [Docker documentation](https://docs.docker.com/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-4 | Authoritative reference for the most widely used container tooling |
| M07-003 | [Docker Compose documentation](https://docs.docker.com/compose/) | Official Documentation | Beginner-Intermediate | Practical | Free | Stage 2-3 | Compose is the standard way to run realistic local stacks and is common in junior DevOps projects |
| M07-007 | [iximiuz Labs](https://labs.iximiuz.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Practical | Freemium | Stage 2-5 | High-quality modern playgrounds and problem-solving challenges for the same topics that appear in interviews |
| M07-009 | [Example Voting App (Docker samples)](https://github.com/dockersamples/example-voting-app) | GitHub Repository / Project | Beginner-Intermediate | Practical | Free | Stage 2-5 | A classic polyglot microservices app used across countless DevOps courses and portfolio projects |
| M07-011 | [DevOps Directive Docker Course](https://github.com/sidpalas/devops-directive-docker-course) | GitHub Repository / Project | Beginner-Intermediate | Practical | Free | Stage 2-3 | Free, modern, project-based course (video plus repo) built around a real three-tier application |
| M07-005 | [Podman documentation](https://docs.podman.io/en/latest/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 3-4 | Podman is the default container tool on RHEL and frequently requested in enterprise roles |
| M07-006 | [OWASP Docker Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html) | Reference / Tool | Intermediate | Theoretical | Free | Stage 3-5 | Compact, authoritative checklist used in security reviews of Dockerfiles and runtime settings |
| M07-008 | [Containers From Scratch (Liz Rice, GOTO 2018)](https://www.youtube.com/watch?v=8fi7uSYlOdc) | Video Course | Intermediate | Combined | Free | Stage 3 | Classic conference talk that permanently demystifies what a container is |
| M07-004 | [Docker: Building best practices](https://docs.docker.com/build/building/best-practices/) | Official Documentation | Intermediate | Practical | Free | Stage 3-4 | Official guidance on the image-optimisation questions that appear in nearly every DevOps interview |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-005 | [Red Hat Topics (DevOps, virtualization, containers, storage and more)](https://www.redhat.com/en/topics) | Tutorial / Guide | Beginner | Free |
| M01-007 | [The Twelve-Factor App](https://12factor.net/) | Standard / Framework | Beginner-Intermediate | Free |
| M12-005 | [Cloud Run documentation](https://docs.cloud.google.com/run/docs) | Official Documentation | Beginner-Intermediate | Free |
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M13-016 | [Trivy documentation](https://trivy.dev/) | Official Documentation | Intermediate | Free |

**Coverage:** 3 theoretical · 9 practical · 4 combined; 7 official docs/standards; 6 with hands-on practice.

## Practical exercises

1. Containerise a Python or Node web app; reduce the image size by 50%+ with a multi-stage build
2. Run the Example Voting App with Docker Compose and break/fix networking between services
3. Scan your image with Trivy and fix critical CVEs
4. Run the same container rootless with Podman
5. Explain what happens (namespaces, cgroups, overlayfs) when you run `docker run`

## Related projects

- **B5 - Dockerise a multi-service application** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b5)
- **I1 - Complete CI/CD pipeline to production-like deployment** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i1)

## Career relevance

Core for all except some pure infrastructure roles; image security is a DevSecOps focus.

## Core vs optional

Mandatory: Docker, Dockerfile, Compose, registries, image security basics. Optional: Podman, container internals depth.

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Bitnami container images and Helm charts (Broadcom)** (Changed, 2025-08-28 (catalog switch); 2025-09-29 (public catalog deletion)): Use official upstream images (postgres, mysql, redis or valkey, etc.), project-maintained Helm charts/operators, or other hardened catalogs (e.g. Docker Hardened Images, described by Docker as free). Temporary only: point images to bitnamilegacy (unpatched).
- **Docker Compose v1 (docker-compose)** (Retired, 2023-07): Use docker compose (space) and Compose Specification files; delete version: lines.
- **Docker Hub pull rate limits** (Still active, 6-hour limits unchanged as of 2026-11-11): Authenticate pulls in CI, use a pull-through cache or mirror (Harbor, Nexus, cloud registry pull-through), or pull from GHCR/ECR Public where available.
- **Play with Docker / Play with Kubernetes** (Shut down, 2026-03-01): iximiuz Labs, Killercoda, Google Cloud Shell, the Docker Desktop Labspaces extension, or local Docker/kind.
- **MinIO community edition** (Archived, 2026-04-25): For labs needing S3: cloud object storage, AIStor Free (free licence), or other S3-compatible open-source stores (evaluate maintenance status).
