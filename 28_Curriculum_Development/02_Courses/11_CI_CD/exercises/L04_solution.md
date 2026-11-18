# C11-L04 Reproducible builds and container images in CI: reference solution and marking notes

Reference: `labs/LAB04_Build_And_Publish_The_Orders_Api_Image/files/orders-api-image.yml`, `files/orders-api/Dockerfile` and `files/version_tags.py`. The workflow passes actionlint 1.7.12 and the lab's static checks; the tag script output shown in the lesson is real. The Docker build, the GHCR push, the multi-platform index and the digest comparison were **not run** (no Docker engine or GitHub account was available while authoring).

## Marking

1. **Pinned base image:** `FROM node:24-slim@sha256:...` in both stages; notes explain that it protects against a moved tag and that an update is a deliberate change (ideally a bot pull request).
2. **Same behaviour:** identical `/version` output and identical file lists; the learner states that image digests may still differ and why that is acceptable.
3. **Releases:** `v0.1.0` gives `0.1.0`, `0.1` and a `sha-` tag; `v0.2.0-rc.1` gives `0.2.0-rc.1` and a `sha-` tag, not `0.2`. Digests recorded.
4. **Rollback drill:** `imagetools create` with no new workflow run; the new tag's digest equals the old one.
5. **Label:** `org.opencontainers.image.revision` equals the SHA of the tagged commit (`git rev-parse v0.1.0^{commit}`).
6. **Hub login:** `docker/login-action` with secret references, no token value anywhere.

## Common deductions

A `latest` tag; `packages: write` at workflow level; a personal access token instead of `GITHUB_TOKEN`; comparing a platform digest with the index digest; deploying by tag in the notes; a `+` in a tag.
