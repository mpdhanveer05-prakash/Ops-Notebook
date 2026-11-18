---
id: C11-L04
course: C11
module: C11-M2
title: Reproducible builds and container images in CI
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L03, C12-L07, C12-L09, C12-L16]
environment: saas-free
cost: "Free on a public GitHub repository; public GHCR packages are free. Private packages and private-repository runner minutes count against the GitHub Free plan allowances (limits checked 2026-11-17)."
tools: ["A free GitHub account (manual part)", "Docker Engine with Buildx (optional, for the local build)", "Python 3 with PyYAML", "Git"]
diagrams: []
labs: [C11-LAB04]
deprecations: [DEP-53, DEP-42]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Reproducible builds and container images in CI

## 1. Lesson introduction

A Brewbase incident review reads like a detective story. On Monday, `orders-api` version "latest" ran fine in staging. On Tuesday the same tag was running in production and rejected every order with a quantity above 10. Nobody had changed the code. Somebody had pushed a new image under the same `latest` tag in between, built on a laptop, and the registry had happily overwritten the old one. There was no way to say which commit was running, and no way to roll back to "what ran on Monday" because Monday's image no longer existed under any name.

This lesson fixes the whole chain. First, **make builds reproducible**, so the same commit gives the same result. Second, **version the output** so that every artifact names its commit. Third, **build and push container images from CI** with Buildx for two CPU architectures, with labels that say where they came from. Fourth, **identify images by digest** and treat tags as moving labels, so promotion and rollback refer to exactly one thing. The Dockerfile itself belongs to C12; here we only drive it from a pipeline.

**The problem this lesson solves:** shipping container images that are traceable to a commit, identical across environments and safe to roll back to.

## 2. Prerequisites

- [C11-L03 Node.js CI for orders-api](L03_Node_Js_CI_For_Orders_Api.md): the workflow this lesson extends, `npm ci`, caching.
- [C12-L07 Writing Dockerfiles and containerising a Node.js service](../../12_Docker/lessons/L07_Writing_Dockerfiles_And_Containerising_A_Node_Js_Service.md) and [C12-L09 BuildKit and Buildx](../../12_Docker/lessons/L09_BuildKit_And_Buildx_Multi_Platform_Builds_Bake_And_Build_Checks.md): how images and multi-platform builds work.
- [C12-L16 Registries, tagging strategy and pull limits](../../12_Docker/lessons/L16_Registries_Tagging_Strategy_And_Pull_Limits.md): tags, digests, registries. Here we apply those ideas inside a pipeline.

**Self-check:**

1. What is a digest? (A content hash such as `sha256:...` that identifies one exact image manifest; it cannot change.)
2. Can two different images have the same tag at different times? (Yes; a tag is a movable pointer.)
3. What does `docker build` produce for a `FROM node:24-slim` base when the tag is updated upstream? (A different image from the same Dockerfile, because the base content changed.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Make builds reproducible with lock files, pinned toolchains and hermetic steps.
2. Version build outputs with semantic versions, build metadata and commit SHAs.
3. Build and push multi-platform container images from CI with Buildx, using immutable tags and digests.
4. Explain why mutable tags such as `latest` break promotion and rollback.

## 4. Conceptual explanation

### 4.1 What "reproducible" means in practice

**Bit-for-bit reproducibility** (the same inputs give a byte-identical output) is a research-grade goal that needs fixed timestamps, file ordering and more (build tools honour a `SOURCE_DATE_EPOCH` variable for this). Most teams aim for **practical reproducibility**: building the same commit twice gives the same *behaviour*, because nothing that matters changed between the builds. The inputs that usually change are:

| Input | How it drifts | The control |
|---|---|---|
| Dependencies | `^8.13.0` resolves to a newer patch tomorrow; a transitive dependency updates | Commit the lock file; install with `npm ci` |
| Toolchain | Runner image upgrades Node.js, npm or the compiler | Name the version (`node-version: 24`, `ubuntu-24.04`); better, build in a pinned container |
| Base image | `FROM node:24-slim` tag moves to a new build | Pin the base image by digest in the Dockerfile (a bot proposes updates) |
| Build environment | Leftover files, environment variables, a warm cache | Clean workspace per job; ephemeral runners; the cache may only speed up |
| Network | A download fails or serves different content | Use a proxy/artifact repository (C11-L06); verify checksums |
| Time and randomness | A timestamp or random ID baked into the output | Inject versions explicitly; avoid embedding "now" |

A **hermetic** step uses only declared inputs: no hidden reads from the network, from `$HOME`, or from the previous job's leftovers. You rarely reach full hermeticity, but each step in that direction removes a class of "it worked yesterday" failures. A cheap test: build the same commit on two different runners and compare the behaviour (or, for a stricter test, the image's file list).

### 4.2 Version schemes

A version should answer "what is this and where did it come from". The common schemes:

- **Semantic versioning** (semver.org, `MAJOR.MINOR.PATCH`, with optional `-pre-release` and `+build-metadata`): the version communicates compatibility. Releases come from Git tags such as `v1.4.0`; the pipeline derives the version from the tag, never from a hand-edited file that can disagree with it.
- **Commit SHA:** unambiguous, and ideal for every build that is not a release. Seven characters are enough for humans; the full SHA is stored in a label.
- **Build number or date-based** (`2026.11.17.3`): convenient for continuously deployed services where "compatibility" is not a property consumers read.

A practical combination: every build gets `sha-<7 characters>`; a release tag adds `1.4.0` and the moving convenience tags `1.4` and `1`; a pre-release tag such as `v2.0.0-rc.1` gets only its exact version. Semver **build metadata** (`1.4.0+3f9c2ab`) is legal for versions but **not for Docker tags**: a tag may contain only letters, digits, underscore, period and hyphen, must not start with a period or hyphen, and is at most 128 characters long. So a `+` must become `-` or be dropped. The script `version_tags.py` in the lab encodes this policy and checks it:

```text
refs/heads/main          -> sha-3f9c2ab, main
refs/tags/v1.4.0         -> 1.4.0, 1.4, 1, sha-3f9c2ab
refs/tags/v2.0.0-rc.1    -> 2.0.0-rc.1, sha-3f9c2ab
refs/heads/feature/x     -> sha-3f9c2ab
'+' in a version: 3f9c2ab (valid semver, invalid as a Docker tag)
is 'latest' ever produced? False
```

(Real output of the lab script. The pipeline itself delegates this logic to `docker/metadata-action`, which has equivalent rules; the script exists so you can see the policy without a network.)

### 4.3 Buildx, BuildKit and multi-platform images

**BuildKit** is Docker's build engine, and **Buildx** is its command-line front end with extra features: multiple build drivers, a build cache you can export and import, and **multi-platform** builds. A multi-platform image is one name that points to an **image index** (a manifest list), which in turn lists one image per platform, for example `linux/amd64` and `linux/arm64`. The client pulls the entry that matches its CPU. This matters because developers use ARM laptops while servers are often x86, and cloud ARM instances are cheaper for many workloads.

In GitHub Actions three actions do the work:

- `docker/setup-qemu-action` registers **QEMU** emulators so an x86 runner can run ARM build steps (slow, but needs nothing else).
- `docker/setup-buildx-action` creates and selects a Buildx builder.
- `docker/build-push-action` runs `docker buildx build` with your inputs (`context`, `platforms`, `tags`, `labels`, `push`, `cache-from`, `cache-to`) and returns outputs such as the image **digest**.

Emulation is the simple route; the fast route is native builders: GitHub offers Linux ARM hosted runners (the runner-images list has `ubuntu-24.04-arm`), and a matrix can build each platform natively and merge the results into one index. The lab uses emulation for simplicity. The current majors of these Docker actions declare the Node.js 24 runtime (checked 2026-11-17), so they work after the Node.js 20 removal (DEP-38).

### 4.4 Labels and annotations

**OCI labels** are key-value metadata stored in the image configuration. The standard keys live under `org.opencontainers.image.*`; the useful ones for CI are `source` (the repository URL), `revision` (the full commit SHA), `version`, `created` and `title`. They answer "which commit built this image?" from the image alone, with `docker inspect` or `docker buildx imagetools inspect`. On GitHub the `source` label has a second effect: it links a container package to its repository, which affects permissions and where the package is shown. `docker/metadata-action` generates the standard labels for you; the lab adds `title`, `source` and `revision` explicitly so the values are visible in the YAML.

### 4.5 Tags versus digests; why `latest` breaks promotion

A **tag** is a name that a registry maps to a digest, and whoever can push can remap it. A **digest** (`sha256:...`) is the hash of the image manifest: if one byte differs, the digest differs. Therefore:

- `orders-api:latest` means "whatever was pushed last". Staging and production can run different images under the same name, and a redeploy can change behaviour without any commit. After an incident, `latest` can no longer be rolled back, because the previous content has lost its name.
- `orders-api:1.4.0` is better, but still a tag; some registries can be configured so tags are **immutable**, but support differs between registries (check yours, not verified here), so treat tags as conventions and digests as truth.
- `orders-api@sha256:9f2c...` is exact. **Promote by digest**: the pipeline records the digest once, after the build, and every later stage (test, staging, production) deploys that digest. Moving an image between registries or adding a new tag does not rebuild it: `docker buildx imagetools create --tag ghcr.io/org/orders-api:1.4.0 ghcr.io/org/orders-api@sha256:...` copies the manifest and adds a tag without building anything.

Keep human-friendly tags (`1.4.0`, `sha-3f9c2ab`) for people, and put the digest in deployment files and release records. A deployment that references only a tag should be treated as a defect to fix. (C11-L18 builds the full promotion flow on this rule.)

### 4.6 Pushing to GitHub Container Registry with `GITHUB_TOKEN`

GitHub's registry is `ghcr.io`. A workflow can push to it using the automatic token, with no stored password, as long as the **job** has `packages: write`:

```yaml
permissions:
  contents: read
jobs:
  image:
    permissions:
      contents: read
      packages: write
    steps:
      - uses: docker/login-action@v4
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
```

Image names must be lower case, and `github.repository_owner` may contain capitals, so the lab lower-cases the owner in a step. The first push creates the package; check its visibility in the package settings. Public packages are free; for private ones, storage and transfer count against your plan (limits change; check them). Give `packages: write` only to the job that publishes, so a compromised test job cannot overwrite your images.

### 4.7 Build in CI, not in the registry

Some registries can build an image for you from a linked repository. **Docker Hub Automated Builds** is deprecated, with access until 1 April 2027 (DEP-53; Docker's own documentation points users to GitHub Actions or Bitbucket Pipelines instead). Registry-side builds cannot run your tests first, cannot use your private runners or caches, and build separately from your pipeline, which breaks "build once". Build in the pipeline, then push the result.

### 4.8 Pull limits and authenticated pulls

A CI job pulls base images (`node:24-slim`) and service images (`postgres:17`) from Docker Hub. Docker Hub rate-limits pulls: 100 pulls per 6 hours for anonymous users (counted per source IP address) and 200 per 6 hours for authenticated personal accounts (DEP-42, checked 2026-11-17; announced tighter limits for April 2025 were not enforced). Shared hosted runners and busy teams can hit the anonymous limit and get `429 Too Many Requests` or `toomanyrequests`. Mitigations: log in with a read-only Docker Hub token stored as a secret (`docker/login-action` with `registry` omitted), reduce pulls with the build cache, and put a **pull-through cache or proxy repository** in front of Hub (Nexus, C11-L06; the diagnosis is practised in C11-L07).

## 5. Architecture and working principles

### 5.1 One build, many names

```text
git tag v1.4.0  ──►  workflow runs once
                      │
   checkout ──► setup-qemu + setup-buildx ──► login (GITHUB_TOKEN, packages: write)
                      │
          metadata-action: tags {1.4.0, 1.4, sha-3f9c2ab}, labels {source, revision, ...}
                      │
          build-push-action: build linux/amd64 + linux/arm64, push
                      │
      registry:  ghcr.io/<owner>/orders-api
                      index  sha256:AAAA...   <- the digest the pipeline prints and records
                        ├── linux/amd64 image
                        └── linux/arm64 image
      tags 1.4.0, 1.4, sha-3f9c2ab all point to index sha256:AAAA...
```

Everything downstream uses `orders-api@sha256:AAAA...`. The three tags are conveniences that happen to point at it now.

### 5.2 The build cache

`cache-from: type=gha` and `cache-to: type=gha,mode=max` store and reuse BuildKit layer cache in the GitHub Actions cache service. Rebuilding the same commit, or a commit that changed only the last layers, reuses unchanged layers, and the log shows `CACHED` against those steps. `mode=max` caches intermediate layers of multi-stage builds too. Like every cache, it must only speed things up: a layer that depends on the network (such as `RUN npm ci`) is reused only while its inputs (the lock file copied in before it) are unchanged. That is why the Dockerfile copies `package.json` and `package-lock.json` before the source (C12-L08).

### 5.3 What the pipeline records

After the push, the job prints and summarises `ghcr.io/<owner>/orders-api@sha256:...`. That string is the artifact's identity. Later lessons store it in a release record and deploy it; a good habit now is to compare the printed digest with what the registry reports (`docker buildx imagetools inspect`), which the lab does.

## 6. Real-world engineering examples

**Example 1: rollback by digest.** A release breaks order creation. The team's release notes list the previous production digest; one command deploys it, in minutes, without a rebuild. A team whose notes only said "1.3.9" discovered that the `1.3.9` tag had been re-pushed during a hotfix and pointed at different content. (Illustrative.)

**Example 2: the ARM laptop.** A developer on an ARM laptop builds `orders-api` locally and pushes it as `latest`; production (x86) fails with `exec format error`. Multi-platform images built in CI, with no manual pushes, remove the problem, and a pipeline-only `packages: write` rule stops manual pushes from laptops.

**Example 3: the 429 at 09:00.** Every morning, many developers' pull requests trigger CI at once; anonymous Docker Hub pulls from a shared IP exceed the limit, and builds fail with `toomanyrequests`. Authenticating the pulls, then adding a proxy cache, ended the failures.

## 7. Technical demonstration

> Environment: the `brewbase` repository from the lab. Hosted commands need a GitHub account; the local steps need Docker Engine. Values such as digests below are placeholders showing the shape of real output, not output from this authoring session (no Docker engine and no GitHub account were used).

### 7.1 The Dockerfile the pipeline builds

```dockerfile
FROM node:24-slim AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

FROM node:24-slim
ARG APP_VERSION=0.0.0-dev
ARG GIT_SHA=unknown
ENV NODE_ENV=production APP_VERSION=${APP_VERSION} GIT_SHA=${GIT_SHA} PORT=3000
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY package.json ./
COPY src ./src
USER node
EXPOSE 3000
CMD ["node", "src/server.js"]
```

The build arguments become environment variables that the stand-in's `/version` endpoint reads, so a running container can state its version and commit. The final stage runs as the unprivileged `node` user.

### 7.2 The workflow's central steps

```yaml
- uses: docker/metadata-action@v6
  id: meta
  with:
    images: ${{ steps.name.outputs.image }}
    tags: |
      type=sha
      type=semver,pattern={{version}}
      type=semver,pattern={{major}}.{{minor}}
      type=ref,event=branch
- uses: docker/build-push-action@v7
  id: build
  with:
    context: orders-api
    platforms: linux/amd64,linux/arm64
    push: true
    tags: ${{ steps.meta.outputs.tags }}
    labels: ${{ steps.meta.outputs.labels }}
    cache-from: type=gha
    cache-to: type=gha,mode=max
```

`steps.build.outputs.digest` is the digest of the pushed index. There is deliberately no `latest` tag. The whole file is `files/orders-api-image.yml` in the lab; it passes `actionlint`.

### 7.3 Inspecting the result

```bash
docker buildx imagetools inspect ghcr.io/<owner>/orders-api:sha-3f9c2ab
```

```text
Name:      ghcr.io/<owner>/orders-api:sha-3f9c2ab
MediaType: application/vnd.oci.image.index.v1+json
Digest:    sha256:<64 hex characters>

Manifests:
  Name:        ghcr.io/<owner>/orders-api:sha-3f9c2ab@sha256:<...>
  Platform:    linux/amd64
  ...
  Name:        ghcr.io/<owner>/orders-api:sha-3f9c2ab@sha256:<...>
  Platform:    linux/arm64
```

Two platforms under one index; the `Digest:` line must equal the digest your workflow printed. Pull it and check the labels:

```bash
docker pull ghcr.io/<owner>/orders-api@sha256:<digest>
docker inspect -f '{{ index .Config.Labels "org.opencontainers.image.revision" }}' ghcr.io/<owner>/orders-api@sha256:<digest>
```

The second command must print the commit SHA of the run.

### 7.4 Tag without rebuilding

```bash
docker buildx imagetools create --tag ghcr.io/<owner>/orders-api:production-candidate \
  ghcr.io/<owner>/orders-api@sha256:<digest>
```

A new tag now points at the same index; no build happened and the digest is unchanged. This is promotion by digest in one command.

### 7.5 The local half of the lab

`check.sh` runs the same Dockerfile locally when Docker is available: it builds with `--build-arg GIT_SHA=...`, checks the revision label, starts the container and reads `/version`. Compare a second build of the same commit: the log shows `CACHED` for the unchanged layers.

## 8. Hands-on lab

**C11-LAB04: Build and publish the orders-api image.** Tier `saas-free`. About 90 minutes. Automation `partial`: local static checks, the tag-policy script and (with Docker) a local image build and run; the GHCR push and the registry-side verification are manual.

1. `bash setup.sh`; look at `orders-api/Dockerfile`.
2. Write `.github/workflows/orders-api-image.yml` (reference in `files/`), run `bash check.sh`.
3. Push to a public GitHub repository; run the workflow on `main`; open the package page and confirm the `sha-` and `main` tags.
4. Push a tag `v0.1.0`; confirm `0.1.0` and `0.1` tags.
5. `docker buildx imagetools inspect` the image: two platforms; compare the digest with the one in the run summary.
6. Re-run the workflow for the same commit: the build log shows cached layers.
7. Pull by digest and read the revision label; create a tag with `imagetools create` without rebuilding.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `denied: permission_denied: write_package` | Job lacks `packages: write`, or the package is linked to another repository | Add the job-level permission; check package settings |
| `invalid reference format: repository name must be lowercase` | Owner name has capitals | Lower-case the owner in a step |
| `exec format error` when running the image | Image built for the wrong platform | Build both platforms; run with the right `--platform` |
| Multi-platform build very slow | QEMU emulation of arm64 | Accept for small images, or build natively on an ARM runner |
| `invalid tag ... may not contain '+'` | Semver build metadata used as a tag | Replace `+` with `-` |
| `toomanyrequests` pulling a base image | Docker Hub anonymous limit | Authenticate; add a proxy cache |
| Digest in the log differs from the registry | Compared a tag from a later push, or a platform digest instead of the index digest | Compare the index digest printed by `build-push-action` |
| Rollback fails because the old tag is gone | Tags were mutable and re-pushed | Record and deploy by digest |
| Build uses stale code | Cache key never changes or `COPY . .` before `npm ci` | Order Dockerfile layers by change frequency |

## 10. Best practices

- Commit lock files; install with `npm ci`; name toolchain versions; pin base images by digest and let a bot update them.
- Derive versions from Git tags; every build gets a `sha-` tag; never push `latest` from CI for deployable services.
- Build once in CI; push only from CI; record the digest and deploy by digest.
- Set OCI `source` and `revision` labels so any image can be traced to a commit.
- Give `packages: write` only to the publishing job; use `GITHUB_TOKEN`, not a personal token.
- Authenticate pulls to Docker Hub and put a proxy in front of it.
- Use the build cache for speed, never for correctness.

## 11. Knowledge check

Answers are in `exercises/L04_answers.md`.

1. **(Multiple choice)** Which is a valid Docker tag?
   a) `1.4.0+3f9c2ab`  b) `-rc1`  c) `1.4.0-3f9c2ab`  d) `release/1.4`

2. **(Multiple choice)** Which statement about digests is correct?
   a) a digest can be moved to another image like a tag  b) a digest identifies exactly one manifest  c) a digest changes whenever you add a tag  d) only Docker Hub has digests

3. **(Conceptual)** Explain, with the Monday/Tuesday story of this lesson, why a deployment that references `orders-api:latest` cannot be rolled back and what to record instead.

4. **(Scenario)** The pipeline builds on a tag push `v1.4.0`. Which tags should the image receive under the lesson's policy? What about `v2.0.0-rc.1`, and why does the pre-release not get the tags `2.0` and `2`?

5. **(Practical)** Write the `permissions` configuration so that only the image-publishing job can push packages, and name the secret used to log in to GHCR.

6. **(Predict the output)** `docker buildx imagetools inspect` shows an index with two platforms. Your workflow printed digest `sha256:AAA...`; the inspect output's top-level `Digest:` is `sha256:AAA...` but the amd64 manifest line shows `sha256:BBB...`. Are they inconsistent? Which digest do you deploy by?

7. **(Scenario)** The build fails at 09:05 with `toomanyrequests: You have reached your unauthenticated pull rate limit`. List two immediate and one structural fix.

8. **(Conceptual)** Name four inputs that make two builds of the same commit differ, and one control for each.

9. **(Scenario)** A teammate proposes enabling registry-side automatic builds instead of a pipeline step, "so developers need not wait". Give the deprecation status and three technical reasons against it.

## 12. Practical assignment

**Scenario.** The release manager wants every `orders-api` release to be traceable to a commit, reproducible, available for amd64 and arm64, and rollback-ready.

**Requirements.** Complete **C11-LAB04** and in addition:

1. Pin the base image in the Dockerfile to `node:24-slim@sha256:<digest>` (look up the digest from the registry; keep the tag for readability) and explain in `IMAGE_NOTES.md` what this protects against and what you must do to update it.
2. Show that two builds of the same commit produce the same behaviour: run both images and compare the `/version` output and the list of files in `/app` (`docker run --rm --entrypoint sh <image> -c 'find /app -type f | sort'`).
3. Release `v0.1.0` and `v0.2.0-rc.1`; record the tags each received and the digest of each in `IMAGE_NOTES.md`.
4. Perform a "rollback drill": from a table of digests in `IMAGE_NOTES.md`, retag the `v0.1.0` digest as `production-candidate` using `imagetools create`, and show that no build ran.
5. Prove the labels: print the revision label of the image and show it equals the commit SHA of the release tag.
6. Authenticate Docker Hub pulls in the workflow (read-only token stored as a repository secret; do not paste it anywhere) or, if you have no Hub account, explain exactly where the step would go and which secret names it uses.

Acceptance: `bash check.sh` passes; the registry shows both platforms for each release; the digest in each run's summary equals the registry's index digest; the rollback drill shows an unchanged digest; no secret value appears in any file. Hints: `exercises/L04_hints.md`. Reference solution: `exercises/L04_solution.md`.

## 13. Lesson summary

- Practical reproducibility means pinning the inputs that drift: dependencies (lock file, `npm ci`), toolchain, base image, environment, and anything time-dependent.
- Derive versions from Git tags. Docker tags cannot contain `+`; every build gets a `sha-` tag; pre-releases get exact tags only; do not publish `latest` for deployable services.
- Buildx with QEMU (or native ARM runners) builds multi-platform images, which are one index pointing to per-platform images.
- OCI labels (`source`, `revision`, `version`) trace an image to its commit; `source` also links a GHCR package to its repository.
- Tags are movable, digests are exact. Promote and roll back by digest; add tags with `imagetools create` instead of rebuilding.
- Push to GHCR with `GITHUB_TOKEN` and `packages: write` on the publishing job only.
- Build in CI, not in the registry (Docker Hub Automated Builds ends 2027-04-01).
- Authenticate Docker Hub pulls (100 per 6 hours anonymous, 200 authenticated) and add a proxy cache.

**Next:** C11-L05 designs the test portfolio and runs integration and end-to-end tests against an ephemeral Compose environment.

## 14. Further learning

All optional.

- **Semantic Versioning 2.0.0** (Tom Preston-Werner and community): the specification behind `MAJOR.MINOR.PATCH`, pre-releases and build metadata. https://semver.org/
- **GitHub Actions documentation** (GitHub): publishing Docker images and working with GHCR from workflows. https://docs.github.com/en/actions
