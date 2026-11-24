---
id: C21-L11
title: "Container image security in depth"
course: C21
module: C21-M4
lesson_number: 11
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A container image is an attack surface with a package count. The default Node.js image contains 400+ packages, dozens of which will have CVEs at any given time. This lesson goes beyond the first-scan lesson in C12 — base-image strategy, multi-stage builds, distroless and hardened bases, digest pinning, Trivy deep scanning (vulnerabilities + misconfigurations + secrets + licences), and Grype as a second engine. The goal is a Brewbase orders-api image with 90% fewer CVEs.

## 2. Prerequisites

- C12-L18: First container image scan
- C21-L09: Software composition analysis and dependency risk

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Measure a container image's attack surface and reduce it by changing base image strategy
2. Scan images with Trivy (vulnerabilities, misconfigurations, secrets, licences) and Grype
3. Enforce digest pinning and automate base-image updates
4. Justify a base-image choice among distro, slim, distroless and hardened-image catalogues

## 4. Conceptual explanation

### Container image attack surface

A container image's attack surface consists of:
- **OS packages**: installed in the base image layer (apt, apk, yum)
- **Language runtime packages**: npm, pip, gems, jars
- **Build tools**: compilers, test frameworks that should not be in production
- **Secrets**: `.env` files, SSH keys, AWS credentials in layers
- **Configuration**: world-writable files, SUID binaries, debug mode enabled

**Attack surface reduction strategy (in order of impact):**

1. **Use a minimal base image** — 80% of CVEs come from OS packages
2. **Multi-stage build** — separate build tools from the runtime image
3. **Non-root user** — if compromised, attacker cannot install system packages
4. **Read-only filesystem** — prevents persistent modification
5. **Drop capabilities** — remove POSIX capabilities not needed at runtime

### Base image comparison

| Base type | Description | CVE count (typical) | Use case |
|---|---|---|---|
| `ubuntu:24.04` | Full OS with package manager | 50-150 CVEs | Debugging, complex dependencies |
| `node:22-slim` | Stripped Ubuntu/Debian | 20-50 CVEs | Node.js with npm required |
| `node:22-alpine` | Alpine Linux, musl libc | 5-15 CVEs | Node.js; check musl compatibility |
| `gcr.io/distroless/nodejs22-debian12` | No shell, no package manager | 1-5 CVEs | Production Node.js apps |
| Docker Hardened Images (node) | Hardened, monitored, SLA | Minimal | Enterprises wanting vendor SLA |
| Chainguard / Wolfi-based | Daily rebuilds, minimal | Near zero | Highest security requirement |

**Distroless benefits:**
- No shell = no `exec` / `kubectl exec` attack surface
- No package manager = no `apt install malware`
- Smaller = faster pull and start
- No debug tools = attacker cannot use them

**Distroless limitations:**
- Cannot `exec` into the container for debugging (use ephemeral debug containers in Kubernetes)
- Some packages require a shell to initialise
- Different base images for different languages

### Multi-stage Dockerfile

```dockerfile
# Stage 1: Build — full Node.js with dev tools
FROM node:22-slim AS builder
WORKDIR /app
COPY package*.json ./
RUN npm ci --include=dev
COPY . .
RUN npm run build

# Stage 2: Production — distroless, only the compiled app
FROM gcr.io/distroless/nodejs22-debian12 AS production
WORKDIR /app
COPY --from=builder /app/dist ./dist
COPY --from=builder /app/node_modules ./node_modules
USER nonroot
EXPOSE 3000
CMD ["dist/index.js"]
```

### Digest pinning

A tag like `node:22-slim` is mutable — the registry can push a new image to the same tag. An attacker who compromises the registry (or a supply-chain attack) can modify what a tag resolves to.

**Digest pinning** pins to the exact SHA256 hash of the image:

```dockerfile
# Mutable — do not use in production
FROM node:22-slim

# Pinned — deterministic; build fails if digest changes
FROM node:22-slim@sha256:abc123def456...
```

**Automated digest updates:** Use Renovate or Dependabot to auto-create PRs when new digests are published for a pinned base.

### Trivy image scanning modes

```bash
# Vulnerabilities + OS packages + language packages
trivy image brewbase-orders-api:latest

# All modes combined
trivy image \
  --scanners vuln,config,secret,license \
  brewbase-orders-api:latest

# SBOM generation (CycloneDX)
trivy image \
  --format cyclonedx \
  --output sbom.json \
  brewbase-orders-api:latest

# Check a Dockerfile for misconfigurations
trivy config Dockerfile

# Fail on CRITICAL and HIGH only
trivy image \
  --severity CRITICAL,HIGH \
  --exit-code 1 \
  brewbase-orders-api:latest
```

### Grype as a second engine

Grype from Anchore uses a different vulnerability database (Anchore's grype-db) and may find CVEs Trivy misses (or vice versa). Running both and unioning the results gives higher confidence.

```bash
# Install Grype
curl -sSfL https://raw.githubusercontent.com/anchore/grype/main/install.sh | sh -s -- -b /usr/local/bin

# Scan an image
grype brewbase-orders-api:latest

# Output in table, JSON, SARIF or CycloneDX format
grype brewbase-orders-api:latest -o sarif > grype.sarif
```

## 5. Architecture and working principles

```mermaid
graph TD
    DOCKERFILE[Dockerfile\nmulti-stage]
    BUILD[docker build\nci/cd pipeline]
    IMAGE[OCI image\ndigest-pinned]
    TRIVY[trivy image\nvuln+config+secret+license]
    GRYPE[grype\nsecond opinion]
    HADOLINT[hadolint\nDockerfile lint]
    GATE{Severity gate\nCRITICAL/HIGH}
    REGISTRY[Local OCI registry\nzot or registry]
    SIGN[cosign sign\nby digest]

    DOCKERFILE --> HADOLINT
    DOCKERFILE --> BUILD --> IMAGE
    IMAGE --> TRIVY --> GATE
    IMAGE --> GRYPE --> GATE
    GATE -->|pass| REGISTRY --> SIGN

    style GATE fill:#fbbc04,color:#000
    style TRIVY fill:#1565c0,color:#fff
    style GRYPE fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The 95% CVE reduction with distroless:** A team measured their Brewbase orders-api image: ubuntu:22.04 base, 1,247 packages, 143 CVEs (28 HIGH, 4 CRITICAL). After switching to `gcr.io/distroless/nodejs22-debian12` with a multi-stage build: 23 packages, 7 CVEs (1 HIGH, 0 CRITICAL). The team went from 4 weekly scanner alerts to 0 for three months. Developer workflow: added an ephemeral debug sidecar in development for `kubectl exec` sessions.

**The `.env` file baked into the image:** A team's CI pipeline built the Docker image inside the application repository directory. The `COPY . .` instruction in their Dockerfile copied the `.env.production` file (containing database credentials) into the image. Trivy's secret scanning found it immediately on the first scan. The image had been pushed to DockerHub (public) and remained there for 11 days before being deleted. Post-incident: `.dockerignore` updated to exclude all `.env*` files; Trivy secret scan added as a gate.

**The base-image CVE that wasn't in the app:** A security team received a Trivy alert for `CVE-2024-9999` in `libssl3` — a critical vulnerability in the base image. The Brewbase application did not use TLS directly (it terminated at the ingress), so the vulnerability was not reachable. The team filed an OpenVEX statement and triaged it as Priority 4 (not reachable). Two weeks later, the base image maintainer released a rebuild with the patched `libssl3`, and the automated digest-update PR merged automatically.

## 7. Technical demonstration

```bash
# --- Baseline measurement ---
docker pull brewbase-orders-api:latest 2>/dev/null || \
  docker build -t brewbase-orders-api:latest -f services/orders-api/Dockerfile services/orders-api/

# Count packages and CVEs with the original image
trivy image --format table brewbase-orders-api:latest 2>&1 | tail -20

echo "=== Package count ==="
trivy image --format json brewbase-orders-api:latest | \
  jq '[.Results[].Packages // [] | length] | add'

echo "=== CVE count by severity ==="
trivy image --format json brewbase-orders-api:latest | \
  jq '[.Results[].Vulnerabilities // [] | .[]] | group_by(.Severity) | map({severity: .[0].Severity, count: length})'

# --- Rewrite the Dockerfile ---
cat > services/orders-api/Dockerfile.hardened << 'EOF'
# Stage 1: Build
FROM node:22-slim@sha256:ACTUAL_DIGEST AS builder
WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production

# Stage 2: Production (distroless)
FROM gcr.io/distroless/nodejs22-debian12@sha256:ACTUAL_DIGEST
WORKDIR /app
COPY --from=builder /app/node_modules ./node_modules
COPY src/ ./src/
USER nonroot:nonroot
EXPOSE 3000
CMD ["src/index.js"]
EOF

# Get actual digests
NODE_DIGEST=$(docker pull node:22-slim --quiet 2>&1 | grep digest || \
  docker inspect node:22-slim --format '{{index .RepoDigests 0}}' | cut -d@ -f2)
echo "node:22-slim digest: $NODE_DIGEST"

# Build hardened image
docker build \
  -t brewbase-orders-api:hardened \
  -f services/orders-api/Dockerfile.hardened \
  services/orders-api/

# --- After measurement ---
echo "=== Hardened image CVEs ==="
trivy image --format json brewbase-orders-api:hardened | \
  jq '[.Results[].Vulnerabilities // [] | .[]] | group_by(.Severity) | map({severity: .[0].Severity, count: length})'

# --- Trivy full scan ---
trivy image \
  --scanners vuln,config,secret,license \
  --format table \
  brewbase-orders-api:hardened

# --- Grype comparison ---
grype brewbase-orders-api:hardened -o table

# --- Hadolint Dockerfile lint ---
hadolint services/orders-api/Dockerfile.hardened

# --- Digest pin automation ---
# Get pinned digest for renovate
docker inspect brewbase-orders-api:hardened \
  --format '{{index .RepoDigests 0}}'

# Trivy gate for CI
trivy image \
  --severity CRITICAL \
  --exit-code 1 \
  brewbase-orders-api:hardened
echo "Trivy gate result: $?"
```

## 8. Hands-on lab

See [labs/LAB11_container_security/README.md](../labs/LAB11_container_security/README.md).

**Goal:** Measure the baseline Brewbase orders-api image (size, package count, CVEs by severity), rebuild it on a distroless or hardened base with a multi-stage build, pin the base by digest, and add a Trivy gate that fails the pipeline on any CRITICAL CVE.

**Success criteria:**
- Before/after table showing CVE reduction by severity
- Multi-stage Dockerfile with distroless or hardened base
- Base image pinned by digest
- Trivy + Hadolint gates in CI; Grype results reconciled with Trivy
- Pipeline blocks a reintroduced vulnerable base

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `COPY . .` without `.dockerignore` | `.env`, `*.pem`, `node_modules` in image | Add `.dockerignore` excluding secrets, build artefacts |
| Distroless with init script | Container fails to start (no `/bin/sh`) | Move initialisation to application code; use entrypoint in distroless |
| Multi-stage missing `--only=production` | Dev dependencies in final image | `npm ci --only=production` or `npm prune --production` before final COPY |
| Digest pinning without update automation | Digest never updated; base falls behind on patches | Add Renovate/Dependabot to watch digest updates |

## 10. Best practices

1. **Measure before optimising** — baseline CVE count, image size and package count before changing anything; the before/after table is the evidence.
2. **Distroless for production, debug sidecar for development** — use ephemeral debug containers (`kubectl debug`) when you need a shell, not a full image.
3. **Multi-stage builds always** — build tools, test frameworks and package caches should never reach production.
4. **Pin base images by digest in production** — tags are mutable; digests are immutable.
5. **Run both Trivy and Grype** — different databases; run both and treat the union as the finding set.

## 11. Knowledge check

1. A distroless container image differs from a slim image in that:
   a) Distroless uses a different Linux kernel version
   b) Distroless contains no shell, no package manager and no debug tools — only the language runtime and application
   c) Distroless images are smaller because they use a different compression algorithm
   d) Distroless images are only available for Java applications

2. Multi-stage Docker builds improve security by:
   a) Encrypting the final image layers
   b) Separating build tools (compilers, test frameworks) from the production image — only the compiled artefacts go into the final stage
   c) Reducing the number of layers in the final image for faster pulls
   d) Automatically removing CVEs found in the first stage

3. Digest pinning a base image (`FROM node:22-slim@sha256:...`) protects against:
   a) CVEs in the base image's OS packages
   b) A supply-chain attack or registry compromise that pushes malicious content to the same tag
   c) Secrets accidentally baked into the image
   d) Non-root privilege escalation inside the container

4. Trivy's `--scanners config` flag scans for:
   a) The same vulnerabilities as `--scanners vuln` but on configuration files
   b) Dockerfile and Kubernetes manifest misconfigurations (privileged containers, capabilities, non-root)
   c) License compliance of installed packages
   d) Git history for leaked credentials

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a "before and after" report for Brewbase orders-api: scan the original image and the hardened image with Trivy and Grype. Present a table with: base image, image size, total package count, CVEs by severity, and secrets found. Calculate the percentage reduction in CVEs.
2. Write a `.dockerignore` file for the Brewbase orders-api that excludes: `.env*` files, test directories, documentation, CI configuration, and git metadata. Explain why each category should be excluded.
3. Research the Chainguard/Wolfi-based `cgr.dev/chainguard/node` images. How does their rebuild cadence (daily) affect vulnerability posture compared to upstream distroless images? What is the trade-off in terms of maintenance burden?

## 13. Lesson summary

Container image security starts with choosing the right base. Distroless and hardened images eliminate 90% of CVEs by removing OS packages, shells and package managers. Multi-stage builds keep build tools out of production. Trivy scans all four attack surfaces simultaneously (vulnerabilities, config, secrets, licences) — Grype provides a second opinion. Pin base images by digest for deterministic, tamper-resistant builds. Automate digest updates with Renovate. Add Trivy as a CI gate that fails on CRITICAL CVEs with available fixes.

## 14. Further learning

- [Distroless images](https://github.com/GoogleContainerTools/distroless) — available images and usage
- [Trivy documentation](https://aquasecurity.github.io/trivy/) — image, filesystem, and config scanning
- [Grype](https://github.com/anchore/grype) — Anchore vulnerability scanner
- [Hadolint](https://hadolint.github.io/hadolint/) — Dockerfile linting rules
- [Docker best practices for security](https://docs.docker.com/develop/security-best-practices/)
