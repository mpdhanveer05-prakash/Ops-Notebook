# C11-L06 Exercise answers

## Exercise 1 — Why artifact repositories exist

**Q: Why would a team run a self-hosted artifact repository rather than pointing builds directly at public registries?**

A proxy repository caches every package or image on first download and serves it on subsequent requests even when the upstream is unavailable, rate-limiting, or has deleted the package. This eliminates three classes of build failure: upstream outages, rate limit errors (Docker Hub: 100 pulls per 6 hours unauthenticated per IP), and deleted packages (the left-pad incident: a package used by millions of projects was unpublished and broke builds worldwide for hours). A hosted repository adds immutable versioning for internal artefacts and an audit log. A group repository combines both behind a single URL so build tools need no upstream awareness.

## Exercise 2 — Repository types

**Q: A developer runs `npm install`. Trace the resolution path through Nexus for a package that is in the hosted repository and for one that is not.**

1. The build tool sends a GET request to the group repository URL.
2. Nexus checks the hosted repository first (member order matters). If the package is there, it is returned immediately.
3. If not in hosted, Nexus checks the proxy repository. If the package is in the proxy cache, it is returned.
4. If not in cache, the proxy fetches from the upstream (registry.npmjs.org), caches it, and returns it.

For a package only in hosted: steps 1 → 2 → return.
For a public package not yet cached: steps 1 → 2 (miss) → 3 (miss) → 4 (upstream fetch, cache, return).
For a public package already cached: steps 1 → 2 (miss) → 3 (cache hit) → return.

**Q: What is the difference between a Nexus proxy repository and a hosted repository?**

A proxy repository is a read-through cache for an upstream registry. It cannot receive publishes. A hosted repository stores artefacts you push to it and cannot fetch from upstream. A group repository presents one or more of each as a single URL.

## Exercise 3 — Tokens and access control

**Q: A CI pipeline needs to push Docker images to the Nexus Docker hosted repository. What is the safest way to authenticate?**

Create a dedicated Nexus user (e.g., `ci-publisher`) with the minimum role needed (nx-repository-write on the Docker hosted repository only). Generate a user token (not a password) for that user. Store the token as a CI secret. Use `docker login <nexus-host>:<port> --username ci-publisher --password-stdin` with the token. Tokens can be revoked without changing the user's password, and the scope is limited to what the pipeline needs.

**Q: `docker pull` returns 401. Anonymous access is off. The pipeline has no `docker login` step. How do you fix it?**

Add a `docker login` step before the pull, using stored CI credentials for the Nexus Docker group repository. If the pipeline should not publish, create a read-only user token and store it as a CI secret. Anonymous access should not be re-enabled; instead, the pipeline's authentication gap is the bug.

## Exercise 4 — Nexus CE vs alternatives

**Q: Compare Nexus CE, GitHub Container Registry (GHCR), JFrog Artifactory, and Harbor for a team that uses GitHub and needs Docker and npm.**

| Factor | Nexus CE | GHCR | JFrog Artifactory Free | Harbor |
|---|---|---|---|---|
| Docker | Yes | Yes | Yes | Yes |
| npm | Yes | No | Yes | No |
| Self-hosted | Yes | No | No (cloud) | Yes |
| Free tier | Full CE feature set | Free for public; storage-limited for private | 2 GB storage | Free (open source) |
| S3 blob store | Pro only | N/A | Yes | Yes |
| Container security scanning | No (Pro has IQ Server) | Dependabot | XRay (Pro) | Trivy built-in |

For a GitHub-native team that only needs Docker: GHCR is the simplest option. For multi-format (npm + Docker) with self-hosting: Nexus CE. For container-focused with built-in security scanning: Harbor.
