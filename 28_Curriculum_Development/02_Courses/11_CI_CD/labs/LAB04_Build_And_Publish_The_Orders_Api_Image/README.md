# C11-LAB04 Build and publish the orders-api image

> Lesson: [C11-L04 Reproducible builds and container images in CI](../../lessons/L04_Reproducible_Builds_And_Container_Images_In_CI.md) · Tier: `saas-free` · Cost: free on a public repository · About 90 minutes · Status: draft, hosted part and Docker build not yet run (see lab.yaml)

## Objective

Extend the CI repository with a workflow that builds a `linux/amd64` and `linux/arm64` image on `main` and on version tags, labels it with source and revision, and pushes it to GitHub Container Registry with SHA and semver tags. Success: `docker buildx imagetools inspect` shows both platforms, the digest printed by the workflow matches the registry, and rebuilding the same commit reuses the cache.

## Environment and cost

A free GitHub account and a public repository (public GHCR packages are free). Locally: Git, Python 3 with PyYAML, and optionally Docker Engine with Buildx for the local build.

## Prerequisites

C11-L03 and sections 1 to 7 of C11-L04.

## Tools and versions

`docker version`, `docker buildx version`. Actions: `docker/setup-qemu-action@v4`, `docker/setup-buildx-action@v4`, `docker/login-action@v4`, `docker/metadata-action@v6`, `docker/build-push-action@v7` (current majors on 2026-11-17, all declaring the Node.js 24 runtime).

## What you will build

```text
~/c11-lab04/brewbase/
  .github/workflows/orders-api-image.yml   you write this
  orders-api/                              stand-in service with a Dockerfile
~/c11-lab04/tools/                         wfcheck.py, version_tags.py
```

## Steps

1. `bash setup.sh`; `cd ~/c11-lab04/brewbase`; read `orders-api/Dockerfile`.
2. `python3 ../tools/version_tags.py` and compare with lesson section 4.2.
3. Write the workflow (reference `files/orders-api-image.yml`). Run `bash check.sh`; with Docker it also builds the image and reads `/version`.
4. Push to a public repository; run the workflow on `main`. Open the package under your profile or repository and note the tags.
5. Tag `v0.1.0` and push the tag. Confirm the tags `0.1.0` and `0.1`.
6. `docker buildx imagetools inspect ghcr.io/<owner>/orders-api:sha-<7 chars>`: two platforms, and a top-level digest equal to the one in the run summary.
7. Run the workflow again for the same commit (workflow_dispatch): the build step log shows `CACHED` for unchanged layers.
8. `docker buildx imagetools create --tag ghcr.io/<owner>/orders-api:candidate ghcr.io/<owner>/orders-api@sha256:<digest>`: a new tag without a build.

## Validation

```bash
bash check.sh
```

Checks the workflow (triggers, permissions, platforms, `GITHUB_TOKEN` login, OCI labels, tag policy, no `latest`, digest printed, cache), the Dockerfile (no `:latest` base, non-root user, `npm ci`), the tag script output and, if Docker is usable, a local build with the revision label and a `/version` request. Registry behaviour is verified by steps 4 to 8.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `permission_denied: write_package` | Missing `packages: write` on the job | Add it to the job |
| `repository name must be lowercase` | Capitals in the owner | Use the lower-casing step |
| Package is private after the first push | Default visibility | Change it in the package settings (public packages are free) |
| `exec format error` | Wrong platform image | Pull with the right `--platform` |
| Slow arm64 build | QEMU emulation | Expected; native runners are the alternative |

## Cleanup

```bash
bash cleanup.sh
```

Delete the container package and the repository from GitHub if you no longer need them.

## Stretch goals

- Pin the base image by digest and let Dependabot propose updates.
- Build each platform natively on `ubuntu-24.04` and `ubuntu-24.04-arm` and merge them into one index.
- Add an SBOM and provenance attestation to the build step and inspect them.
