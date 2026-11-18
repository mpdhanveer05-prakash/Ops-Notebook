---
id: C11-L06
course: C11
module: C11-M2
title: Artifact repositories with Nexus Repository Community Edition
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L04, C12-L04]
environment: local-containers
cost: "Free"
tools: ["Docker Engine with Compose v2", "curl", "npm", "dotnet CLI", "pip"]
diagrams: []
labs: [C11-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Artifact repositories with Nexus Repository Community Edition

## 1. Lesson introduction

By lesson four, every Brewbase service builds in CI and publishes a Docker image to GitHub Container Registry. That works until the CDN throttles your Docker Hub pulls at 100 per six hours, `npm install` refuses because registry.npmjs.org is unreachable, and your `.NET` build fails because a NuGet package was yanked by its author. Each of those is a story that happened to real teams on a real deadline.

An **artifact repository** is a caching and distribution layer that sits between your builds and the upstream world. It stores every package your code has ever asked for so it can serve it again, even when the upstream is down, rate-limiting you, or has deleted the package you depended on. It also stores the packages and images your builds *produce*, with immutable versioning and an audit trail. Nexus Repository Community Edition (CE) is the free, self-hosted tier of the most widely deployed repository manager in enterprises. It supports every format Brewbase needs: npm, NuGet, PyPI and Docker.

**The problem this lesson solves:** builds that break because of upstream unreliability, rate limits or deleted packages, and release artefacts that cannot be traced to their source commit.

## 2. Prerequisites

- [C11-L04 Reproducible builds and container images in CI](L04_Reproducible_Builds_And_Container_Images_In_CI.md): Docker builds, multi-stage Dockerfiles, image tagging and pushing.
- [C12-L04 Volumes, bind mounts and storage](../../12_Docker/lessons/L04_Volumes_Bind_Mounts_And_Storage.md): named volumes, volume mounts in Compose.

**Self-check:**

1. What is the difference between a Docker registry and a Docker repository? (A registry is the server; a repository within it is one named image with multiple tags.)
2. What does `--mount=type=cache` in a Dockerfile do? (It attaches a build cache mount that persists between builds without entering the final image layer.)
3. Why does pinning a package version not guarantee a reproducible build? (The package at that version could be deleted, re-published, or the registry could be unavailable.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain why teams run a self-hosted artifact repository—dependency proxying, build reproducibility, release immutability, audit trail and outage protection.
2. Configure hosted, proxy and group repositories in Nexus CE for npm, NuGet, PyPI and Docker formats.
3. Publish packages and images from pipelines using scoped user tokens instead of personal passwords.
4. Compare Nexus CE with JFrog Artifactory, cloud registries and Harbor, and choose appropriately for a given organisation.

## 4. Conceptual explanation

### 4.1 Why artifact repositories exist

| Pain point | Without a repository | With a repository |
|---|---|---|
| Rate limiting | Docker Hub: 100 pulls / 6 h (unauthenticated) | One pull from Docker Hub, then served locally forever |
| Deleted packages | `npm install` fails; `left-pad` incident (2016) | Locally cached copy still serves |
| Upstream outage | `pip install` hangs; build fails | Cache serves the last-known-good version |
| Build reproducibility | Different versions on different days | Proxy records exact version for every build |
| Release immutability | Anyone can overwrite `latest` | Hosted repositories enforce write-once tags |
| Audit and compliance | No log of what was consumed | Every download logged with timestamp and requester |
| Inner-source sharing | No easy way to share internal packages | Host internal packages alongside proxied public ones |

### 4.2 Repository types

Nexus (and every comparable tool) defines three repository types that compose into a single resolution path:

| Type | What it does | Nexus term | Artifactory term |
|---|---|---|---|
| **Proxy** | Caches upstream content on first request | proxy | remote |
| **Hosted** | Stores artefacts you publish yourself | hosted | local |
| **Group** | Presents proxy + hosted as one URL | group | virtual |

Build tools are pointed at the **group URL**. Nexus checks the hosted repository first (your published packages), then the proxy cache, then the upstream. The build tool never has to know about the upstream; it only ever talks to Nexus.

### 4.3 Nexus CE capabilities and limits

Nexus Repository Community Edition is free, open-source and self-hosted. As of 2026 it supports:

- **Formats**: npm, NuGet, PyPI, Docker, Maven, Helm, raw, APT, Yum and several others.
- **Unlimited repositories and storage** (bounded only by your disk).
- **User-defined roles and tokens** for access control.
- **Cleanup policies** to expire old snapshots.
- **REST API** for scripting and automation.

What CE does not include compared to Nexus Repository Pro:

- High-availability clustering.
- Advanced security scanning (IQ Server integration).
- S3/Azure blob store backends (Pro only as of 3.x).
- Some report and analytics features.

### Key terms

| Term | Definition |
|---|---|
| Blob store | The on-disk storage location where Nexus persists binary artefacts |
| Component | A versioned unit of content (package, image layer) in Nexus |
| Asset | A specific file that belongs to a component (e.g., the `.tgz` for an npm component) |
| Cleanup policy | A rule that deletes components older than N days or last-downloaded more than N days ago |
| Token | A scoped credential for a Nexus user, used instead of their password in tooling |
| Group repository | A virtual repository that aggregates hosted and proxy repos into one URL |
| Anonymous access | Nexus setting that allows unauthenticated reads; disabled by default in production |

## 5. Architecture and working principles

```mermaid
%% C11-D03 Hosted, proxy and group repositories in an artifact flow
graph TD
    subgraph "Brewbase build"
        NM[npm install\n.npmrc → group URL]
        NU[dotnet restore\nnuget.config → group URL]
        PY[pip install\npip.conf → group URL]
        DK[docker pull\ndaemon → Docker group]
    end

    subgraph "Nexus CE"
        subgraph "npm"
            NG[npm-group]
            NH[npm-hosted]
            NP[npm-proxy\nupstream: registry.npmjs.org]
        end
        subgraph "NuGet"
            UG[nuget-group]
            UH[nuget-hosted]
            UP[nuget-proxy\nupstream: api.nuget.org]
        end
        subgraph "PyPI"
            YG[pypi-group]
            YH[pypi-hosted]
            YP[pypi-proxy\nupstream: pypi.org]
        end
        subgraph "Docker"
            DH[docker-hosted\nport 5000]
        end
    end

    NM --> NG --> NH & NP
    NU --> UG --> UH & UP
    PY --> YG --> YH & YP
    DK --> DH

    NP -->|cache miss| NPM[registry.npmjs.org]
    UP -->|cache miss| NUG[api.nuget.org]
    YP -->|cache miss| PYPI[pypi.org]
```

**Request flow for a cache hit:** build tool asks group → group checks hosted (miss) → group checks proxy → proxy has the cached copy → returns without calling upstream.

**Request flow for a cache miss:** same path until proxy has no copy → proxy fetches from upstream → stores in its blob store → returns to group → returned to build tool. Subsequent requests are cache hits.

## 6. Real-world engineering examples

**Case 1 — Startup with one developer:** A single-developer shop starts using Nexus CE to proxy Docker Hub. After one week, their runner's 100-pull-per-6-hour Docker Hub limit stops being triggered. CI is 30% faster because layers are served from localhost.

**Case 2 — Enterprise migration:** A bank cannot allow builds to contact the public internet. All CI runners have no outbound internet access. Nexus CE runs in a DMZ that proxies approved upstreams. Build teams configure `.npmrc` to point at the internal group URL and nothing changes in their code.

**Case 3 — Internal package sharing:** The platform team builds a shared logging library for all Node.js services. They publish it to the `npm-hosted` repo in Nexus. All other service pipelines install it from the `npm-group`. The library is never on the public npm registry.

**Case 4 — Post-incident immutability:** A developer accidentally publishes `orders-api:2.3.0` with a bug, then tries to overwrite it. The `docker-hosted` repository is configured to disallow overwrites (`allow redeploy: false`). The accidental publish becomes a named version with a known SHA, and version `2.3.1` is published instead.

## 7. Technical demonstration

### 7.1 Start Nexus CE in Docker

```bash
# Create a named volume for Nexus data
docker volume create nexus-data

# Run Nexus CE (the image is sonatype/nexus3 on Docker Hub)
docker run -d \
  --name nexus \
  -p 8081:8081 \
  -p 5000:5000 \
  -v nexus-data:/nexus-data \
  --memory=4g \
  sonatype/nexus3:3.76.0

# Wait for startup (takes 1-3 minutes on a fresh volume)
docker logs -f nexus 2>&1 | grep -m1 "Started Sonatype Nexus"
# Expected: Started Sonatype Nexus OSS 3.76.0

# Retrieve the admin password from the volume
docker exec nexus cat /nexus-data/admin.password
# Expected: a UUID such as 72c3b4a1-...
```

### 7.2 Bootstrap via REST API

```bash
NEXUS=http://localhost:8081
PASS=$(docker exec nexus cat /nexus-data/admin.password)

# Change admin password
curl -s -u "admin:${PASS}" -X PUT \
  "${NEXUS}/service/rest/v1/security/users/admin/change-password" \
  -H "Content-Type: text/plain" \
  -d "adminpass123"
# Expected: HTTP 204

# Disable anonymous access
curl -s -u "admin:adminpass123" -X PUT \
  "${NEXUS}/service/rest/v1/security/anonymous" \
  -H "Content-Type: application/json" \
  -d '{"enabled":false,"userId":"anonymous","realmName":"NexusAuthorizingRealm"}'
# Expected: HTTP 200 with {"enabled":false,...}
```

### 7.3 Create an npm proxy repository

```bash
curl -s -u "admin:adminpass123" -X POST \
  "${NEXUS}/service/rest/v1/repositories/npm/proxy" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "npm-proxy",
    "online": true,
    "storage": {"blobStoreName": "default", "strictContentTypeValidation": true},
    "proxy": {"remoteUrl": "https://registry.npmjs.org", "contentMaxAge": 1440, "metadataMaxAge": 1440},
    "httpClient": {"blocked": false, "autoBlock": true},
    "negativeCache": {"enabled": true, "timeToLive": 1440},
    "npm": {}
  }'
# Expected: HTTP 201
```

### 7.4 Configure .npmrc to use the group

```bash
# In the project root (or in the pipeline environment)
echo "registry=http://localhost:8081/repository/npm-group/" >> .npmrc
echo "//localhost:8081/repository/npm-group/:_auth=$(echo -n 'ci-user:cipass123' | base64)" >> .npmrc

npm install
# Expected: packages resolved from localhost:8081, not registry.npmjs.org
# npm output shows: added NNN packages from NNN contributors
```

### 7.5 Publish a Docker image to Nexus

```bash
# Log in using a token (not the admin password)
docker login localhost:5000 -u ci-user -p <user-token>
# Expected: Login Succeeded

# Tag and push
docker tag orders-api:1.0.0 localhost:5000/brewbase/orders-api:1.0.0
docker push localhost:5000/brewbase/orders-api:1.0.0
# Expected:
# The push refers to repository [localhost:5000/brewbase/orders-api]
# 1.0.0: digest: sha256:abc123... size: 1234
```

## 8. Hands-on lab

**Lab C11-LAB06 — Run Nexus CE as Brewbase's artifact repository**

Tier: local-containers | Cost: Free (requires 4 GB RAM for the Nexus JVM)

In this lab you:

1. Start Nexus CE alongside Brewbase services using Docker Compose.
2. Create npm, NuGet and PyPI proxy, hosted and group repositories via the REST API.
3. Create a Docker hosted repository on port 5000.
4. Configure `orders-api` and `inventory-api` builds to resolve packages through the Nexus group repositories.
5. Publish an npm scoped package and a Docker image from a local build script.
6. Configure a cleanup policy to delete components not downloaded in 90 days.

See [`../labs/LAB06_Run_Nexus_CE_As_Brewbase_Artifact_Repository/README.md`](../labs/LAB06_Run_Nexus_CE_As_Brewbase_Artifact_Repository/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Nexus starts then exits with OOM | JVM heap too large for host RAM | Add `INSTALL4J_ADD_VM_PARAMS=-Xms1g -Xmx2g` env var; allocate at least 4 GB to the container |
| `401 Unauthorized` from npm | `.npmrc` token not set or expired | Regenerate user token in Nexus UI → Security → Users; re-encode as base64 in `.npmrc` |
| `403 Forbidden` on push | User role lacks `nx-repository-view-*-*-add` privilege | Add the publish privilege to the CI user's role |
| Group repository returns 404 | Proxy member not added to group | Edit the group repository and add the proxy as a member |
| Docker push fails: `unauthorized` | Docker group does not support push; only hosted does | Push to `docker-hosted` URL (port 5000), not to the group |
| Proxy does not cache; re-fetches every time | `contentMaxAge` set to 0 | Set `contentMaxAge` to 1440 (24 h) or higher |
| `pip install` fails with SSL error | Nexus behind self-signed TLS cert | Add cert to trust store or set `trusted-host` in `pip.conf` |
| Cleanup policy deletes a live release | Policy applies to hosted repo containing pinned releases | Create a separate blob store / retention policy for release vs snapshot repos |

## 10. Best practices

1. **Never point build tools directly at a hosted repository.** Always go through a group so you can add or reorder members without changing client config.
2. **Use user tokens, not passwords.** A token can be revoked without changing the user's password. Rotate tokens in CI secrets when staff leave.
3. **Disable anonymous access** in production unless you have a deliberate open-source sharing policy.
4. **Keep one blob store per concern**: a `releases` blob store with a long retention policy, a `snapshots` blob store with a short one, and a `proxied` blob store for cached upstream content.
5. **Set memory limits** on the Nexus container. The JVM will consume all available RAM if you do not. `INSTALL4J_ADD_VM_PARAMS=-Xms1g -Xmx2g` is a reasonable starting point for a team repository.
6. **Back up the blob store and the database together.** Nexus stores metadata in an embedded Orient DB (older versions) or H2 (newer). Both must be backed up consistently with the blob store.
7. **Pin the Nexus image tag** in Compose and test upgrades in a staging instance before production.
8. **Configure health checks** in Compose so dependent services wait for Nexus to be ready before running builds.

## 11. Knowledge check

1. A developer says "I pinned every package to an exact version, so my builds are reproducible." What risk does a proxy repository address that pinning alone does not?

2. You create an `npm-proxy` repository and an `npm-hosted` repository. A developer installs a package from the group and gets a version from the upstream. Next week they try `npm install` with the same lockfile and get a 404. What is the most likely cause?

3. In Nexus, what is the difference between a component and an asset?

4. Your CI pipeline pushes a Docker image to `localhost:5000/brewbase/orders-api:1.0.0`. Pushing the same tag again fails with "405 Method Not Allowed". What repository setting caused this, and is it desirable?

5. A new team member sets up a local `.npmrc` pointing at the Nexus npm group. They get `401 Unauthorized`. They try the admin password and it works. What is wrong with this setup?

6. Compare Nexus CE Docker hosted repository with GitHub Container Registry (GHCR) for a team that uses GitHub for source control. Name two reasons to prefer each.

7. Your Nexus instance is consuming 50 GB of disk. Most of that is cached PyPI packages. How would you reclaim space without breaking ongoing builds?

8. What is the purpose of a **group** repository in Nexus, and why should build tools always be pointed at the group rather than individual proxy or hosted repositories?

## 12. Practical assignment

The Brewbase `inventory-api` is a .NET service. Its build currently runs `dotnet restore` against `nuget.org`. You have a Nexus CE instance running from the lab.

1. Create a NuGet proxy repository named `nuget-proxy` pointing at `https://api.nuget.org/v3/index.json`.
2. Create a NuGet hosted repository named `nuget-hosted` for internal packages.
3. Create a NuGet group repository named `nuget-group` with `nuget-hosted` and `nuget-proxy` as members (hosted first).
4. Add a `nuget.config` to the `inventory-api` project that points `dotnet restore` at the group URL using a service user token.
5. Run `dotnet restore` and confirm packages are served from Nexus (check the Nexus browse UI; the components should appear under `nuget-proxy`).
6. Add an entry to the GitHub Actions workflow from L04 that runs `dotnet restore --source https://nexus:8081/repository/nuget-group/index.json` using a repository secret for the token.

Document any gotchas you encounter in a short note (one paragraph) explaining what a new team member would need to know to repeat this setup.

## 13. Lesson summary

An artifact repository like Nexus CE solves three distinct problems: it shields builds from upstream outages and rate limits by proxying public registries; it provides a home for internal packages and images with immutable versioning; and it creates an audit trail of exactly what every build consumed.

The three repository types—proxy, hosted and group—compose into a single URL that build tools can be pointed at without knowledge of the underlying structure. Nexus CE supports npm, NuGet, PyPI and Docker out of the box at no cost.

Access control uses roles and user tokens rather than shared passwords, making it safe to rotate credentials and audit who published what. Cleanup policies and sized blob stores prevent unchecked disk growth.

The main alternatives—JFrog Artifactory, GHCR, GitLab Registry and Harbor—each have trade-offs around cost, format support, cloud integration and operational complexity. Nexus CE is a strong default for teams that need multi-format support and full self-hosting at zero licence cost.

## 14. Further learning

- [Nexus Repository CE documentation](https://help.sonatype.com/en/sonatype-nexus-repository.html): REST API reference, repository format guides, cleanup policies.
- [Nexus Repository Community Edition vs Pro comparison](https://www.sonatype.com/products/repository-oss-vs-pro-features): Feature matrix for deciding when to upgrade.
- [JFrog Artifactory free tier](https://jfrog.com/community/open-source/): If you need S3 blob store or deeper Xray scanning.
- [Harbor](https://goharbor.io/): CNCF container registry with built-in image scanning; Docker-only but very popular for Kubernetes environments.
- [GitHub Container Registry (GHCR)](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry): Zero-ops option if your team is already on GitHub.
- [OCI Distribution Specification](https://github.com/opencontainers/distribution-spec): The standard that Docker Hub, GHCR, Nexus and Harbor all implement.
