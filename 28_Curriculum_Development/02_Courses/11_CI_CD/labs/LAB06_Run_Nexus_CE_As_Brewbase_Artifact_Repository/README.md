# C11-LAB06: Run Nexus CE as Brewbase's artifact repository

**Tier:** local-containers. **Cost:** Free (Nexus Repository Community Edition; allocate about 4 GB RAM). **Time:** 60 to 90 minutes. **Automation:** manual.

## Objective

Start Nexus CE with Docker Compose, create npm, NuGet and PyPI proxy, hosted and group repositories plus a Docker hosted repository, configure the Brewbase `web`, `worker` and `orders-api` builds to resolve dependencies through the groups, and publish an npm package and a Docker image from a local build. Success: a second clean build with outbound internet blocked for the build container still resolves all dependencies from Nexus, and the published npm package and Docker image appear in the hosted repositories with their version tags.

## Environment and cost

- Ubuntu 24.04 host (or WSL2) with Docker Engine and Compose v2.
- Nexus Repository Community Edition 3.70+. No licence required.
- Allocate at least 4 GB RAM and 10 GB disk for the lab.

## Prerequisites

C11-L06 (the lesson), C11-LAB04 (Reproducible builds, establishes the Docker build patterns), and familiarity with Docker Compose.

## What you will configure

```text
Nexus CE
 ├── npm-proxy     (upstream: registry.npmjs.org)
 ├── npm-hosted    (internal packages)
 ├── npm-group     (members: npm-hosted, npm-proxy)
 ├── pypi-proxy    (upstream: pypi.org)
 ├── pypi-hosted
 ├── pypi-group
 ├── nuget-proxy   (upstream: api.nuget.org)
 ├── nuget-hosted
 ├── nuget-group
 └── docker-hosted (HTTP connector on port 5001)
```

## Steps

1. **Start Nexus CE** with the provided `docker-compose.yml`. Wait about 2 minutes, then retrieve the initial admin password from `/nexus-data/admin.password` inside the container and log in at `http://localhost:8081`.
2. **Change the admin password** and disable anonymous access.
3. **Create repositories** (via UI or the REST API scripts in `solution.md`): npm, NuGet and PyPI proxy, hosted and group repositories. Create a Docker hosted repository with an HTTP connector on port 5001.
4. **Create a CI user** (`ci-publisher`) with write access to the hosted repositories. Generate a user token.
5. **Configure build tools** to point at the group URLs: `.npmrc` for `web/`, `pip.conf` for `worker/`, `nuget.config` for `orders-api/`.
6. **Run each build** to seed the proxy cache: `npm install` in `web/`, `pip install` in `worker/`, `dotnet restore` in `orders-api/`.
7. **Verify caching**: block outbound internet on the build container network and confirm all three builds still complete.
8. **Publish an internal npm package** to `npm-hosted` and an image to `docker-hosted`. Verify they appear in the Nexus Browse view.

## Common mistakes

- Nexus JVM heap: set `INSTALL4J_ADD_VM_PARAMS="-Xms2703m -Xmx2703m"` or the UI will not start under 4 GB.
- Group member order: `npm-hosted` must be listed before `npm-proxy` in the group so internal packages take precedence.
- Docker daemon `insecure-registries`: add `"localhost:5001"` (the hosted port) to `/etc/docker/daemon.json` before `docker push`.
- PyPI authentication: pip requires credentials in the index URL (`http://user:token@host/...`) or in `.netrc`; a bare URL returns 401.

## Success criteria

- `npm install`, `pip install -r requirements.txt` and `dotnet restore` all complete when outbound internet is blocked (proving they resolve from Nexus).
- The npm package and Docker image appear in the hosted repositories in the Nexus Browse view with the expected version and tag.
- A new user token (not the admin password) is used for all pipeline authentication.
