---
id: C12-L05
course: C12
module: C12-M2
title: Images, layers, tags and digests
level: beginner
type: mixed
estimated_minutes: 90
prerequisites: [C12-L03, C12-L04]
environment: local-containers
cost: "Free. Docker Engine and public images from Docker Hub; a free Docker Hub account is optional (it raises pull limits)."
tools: ["Docker Engine with the Buildx plugin", "dive (optional)", "Python 3 (offline reference parser)", "jq (optional)"]
diagrams: [C12-D06]
labs: [C12-LAB05]
deprecations: [DEP-27, DEP-42]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Images, layers, tags and digests

## 1. Lesson introduction

On Monday the Brewbase CI pipeline builds `orders-api` on top of `node:24-alpine`. On Thursday the same Dockerfile, unchanged, produces an image that behaves differently: a library was updated in the base image overnight. Nobody changed any Brewbase code, and yet a different image shipped. A colleague says, "That is what tags are." Another asks why a one-line change to the application made the next pull download 200 megabytes. A third wants to know whether it is safe to take a database image from a project with a familiar name on Docker Hub.

All three questions are about what an image really is. An image is not one big file. It is a stack of read-only layers, each identified by a hash, described by a configuration and a manifest, and found through a name that may or may not be stable. When you understand that structure you can pin exactly what you run, avoid re-downloading what you already have, read what is inside an image before trusting it, and choose base images deliberately.

**The problem this lesson solves:** people treat image names as if they were versions. They are not: a tag is a movable label. Without understanding references, layers and digests, builds are not reproducible, downloads are wasteful, and images are trusted without evidence.

## 2. Prerequisites

- C12-L03: the OCI image specification, manifests, config, layers and digests, and the distribution API.
- C12-L04: running and inspecting containers with the `docker` CLI.
- Docker Engine on Ubuntu 24.04 (or equivalent) with internet access to Docker Hub. About 200 MB of free disk for the lab images; sizes vary by release.

**Self-check:**

1. What is a digest? (The SHA-256 hash of an object's bytes, written `sha256:<64 hex>`; it identifies content, not a name.)
2. What does an image manifest list? (The config blob and the ordered layer blobs, each with media type, digest and size.)
3. What does `docker run nginx` do if no `nginx` image exists locally? (It pulls `docker.io/library/nginx:latest` from Docker Hub first.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how an image is assembled from content-addressed layers, a config and a manifest, and how multi-arch indexes select a platform.
2. Distinguish mutable tags from immutable digests and pull an image by digest.
3. Inspect image history and layer contents with `docker image history`, `inspect` and `dive`.
4. Choose trustworthy base images (Docker Official Images, verified publishers, upstream projects) and explain the Bitnami catalogue change.

## 4. Conceptual explanation

### 4.1 Anatomy of an image reference

An **image reference** is the text you give to `docker run`, `docker pull` or a `FROM` line. Its full shape is:

```text
[registry[:port]/][namespace/]repository[:tag][@sha256:digest]
```

Examples and what each part means:

| Reference | Registry | Repository | Tag | Digest |
|---|---|---|---|---|
| `nginx` | `docker.io` (default) | `library/nginx` | `latest` (default) | none |
| `nginx:1.27` | `docker.io` | `library/nginx` | `1.27` | none |
| `grafana/grafana` | `docker.io` | `grafana/grafana` | `latest` | none |
| `ghcr.io/acme/orders:v3` | `ghcr.io` | `acme/orders` | `v3` | none |
| `localhost:5000/team/api:dev` | `localhost:5000` | `team/api` | `dev` | none |
| `alpine@sha256:<64 hex>` | `docker.io` | `library/alpine` | none | the hash |
| `postgres:18@sha256:<64 hex>` | `docker.io` | `library/postgres` | `18` (ignored) | the hash |

The rules the Docker CLI applies: if the first path component contains a dot or a colon, or is `localhost`, it is a registry host; otherwise the registry is Docker Hub and a single-component name gets the `library/` namespace (Docker's own curated images). With no tag and no digest, the tag is `latest`. If both a tag and a digest are present, **the digest wins and the tag is only a comment**. The lab includes a small parser that applies these rules so you can test yourself offline.

### 4.2 Layers

A **layer** is a tar archive containing the file changes made by one build step: files added, changed or removed (removal is recorded with a whiteout, as in C12-L02). The final filesystem is the layers applied in order. Layers have three properties that matter:

- **They are content-addressed.** A layer is stored under the SHA-256 of its bytes (the compressed form is what travels over the network). Two layers with identical content have the same digest, so a registry or a Docker host stores them once.
- **They are shared.** If three Brewbase images start from the same base image, the base layers exist once on disk and are downloaded once. A `docker pull` skips layers you already have ("Already exists" in the output).
- **They are immutable.** A running container adds a thin writable layer on top (the overlay `upperdir`); the image layers below never change.

Two digests exist for each layer, and people confuse them. The **layer digest** (in the manifest) is the hash of the *compressed* blob. The **diff ID** (in the config, under `rootfs.diff_ids`) is the hash of the *uncompressed* tar. Docker's `RootFS.Layers` field shows diff IDs.

The **image config** records, besides the diff IDs, the default command and entrypoint, environment, working directory, exposed ports, user and the **history**: one entry per build step with the command that created it (`created_by`) and whether it produced a layer. Steps such as `ENV` or `CMD` change only the config and add no layer. The **image ID** that Docker shows is the digest of the config (with the classic image store).

### 4.3 Manifests, indexes and platforms

A **manifest** lists one config and its layers for **one platform** (an operating system and CPU architecture, for example `linux/amd64`). Most popular images are published for several platforms, so the tag points to an **image index** (also called a manifest list): a small JSON document with one entry per platform, each naming the digest of that platform's manifest. Figure 1 shows the chain.

```mermaid
%% C12-D06 Image index manifest config and layers
%% Used in: C12-L05. Alt text: A tag points to an image index. The index lists one manifest per platform, such as linux/amd64 and linux/arm64. Each manifest points to one config blob and an ordered list of layer blobs. Different images can point at the same layer blob, so that layer is stored once.
flowchart TB
    T["Tag: nginx:1.27 (mutable pointer)"] --> I["Image index (manifest list)"]
    I -->|"platform linux/amd64"| MA["Manifest amd64 (digest sha256:...)"]
    I -->|"platform linux/arm64"| MB["Manifest arm64 (digest sha256:...)"]
    MA --> CA["Config blob: env, cmd, diff_ids, history"]
    MA --> LA1["Layer 1 (tar+gzip)"]
    MA --> LA2["Layer 2 (tar+gzip)"]
    MB --> CB["Config blob"]
    MB --> LB1["Layer 1"]
    X["Another image, same base"] --> LA1
    D["Reference by digest: repo@sha256:... (immutable)"] -.-> MA
    classDef shared fill:#bbf7d0,stroke:#166534,color:#1c1917
    class LA1 shared
```

*Figure 1. Image index, manifest, config and layers.*

How to read it:

1. A **tag** such as `nginx:1.27` is a mutable pointer held by the registry. It points to an image index.
2. The **index** has one entry per platform. When you `docker pull` on an Intel or AMD machine, the client picks the `linux/amd64` entry; on a Raspberry Pi or an Apple-silicon Linux VM it picks `linux/arm64`.
3. Each **manifest** names exactly one config blob and an ordered list of layer blobs.
4. Layers are stored by digest. The highlighted layer is used by two different images, so it is stored once.
5. A reference by **digest** (dashed arrow) names an exact manifest and can never point at different content.

**Alt text:** A tag points to an index, which points to per-platform manifests, each with a config and layers; two images can share one layer, and a digest reference pins an exact manifest.

You choose a platform with `--platform`: `docker pull --platform linux/arm64 alpine`. You can pull an image for a foreign architecture, but you cannot run it without emulation (QEMU through binfmt); without it you get `exec format error`. Newer images built with BuildKit also add entries to the index with platform `unknown/unknown`: these are **attestations** (provenance and SBOM documents), not runnable images.

### 4.4 Tags are mutable, digests are not

A **tag** is a name that a publisher can move at any time. `nginx:1.27` may later point to a rebuilt image with security fixes; `node:24-alpine` moves forward as new patch releases appear; `latest` is *only a tag*, applied by convention or by default, and means nothing about being the newest or the best. Moving tags are useful (you get fixes) and dangerous (the image changed without your Dockerfile changing, as in the introduction).

A **digest** names exact content. `alpine@sha256:<hash>` can never refer to different bytes: if anything changed, the hash would differ. Pinning by digest gives **reproducible** builds and deployments, and it lets you prove what ran. The cost is that you must update the digest deliberately to get fixes; tools such as Renovate and Dependabot automate that by opening a pull request when a tag moves.

Which digest? The **index digest** is the digest of the multi-platform index and keeps your reference portable across amd64 and arm64 machines. A **manifest digest** names one platform. Both are valid; pin the index unless you must pin a platform. A practical policy: use readable tags in development (`node:24-alpine`) and digest-pinned references (tag plus digest, `node:24-alpine@sha256:...`) for what you deploy, refreshed by automation. The tag documents the intent and the digest fixes the content.

### 4.5 Seeing inside an image

You do not need to run an image to read it.

- `docker image ls --digests` lists local images with their digests.
- `docker image inspect IMAGE` prints the config: `Architecture`, `Os`, `Config.Env`, `Config.Cmd`, `Config.Entrypoint`, `Config.User`, `RootFS.Layers`.
- `docker image history --no-trunc IMAGE` lists the build steps with the full command and the size each added.
- `docker buildx imagetools inspect IMAGE` shows the index and all its platforms without pulling the image.
- `docker save IMAGE -o file.tar` exports the image so you can read the layout (C12-L03).
- **dive** is a free tool that shows each layer's file changes in a terminal interface and estimates wasted space (files overwritten or deleted in later layers still occupy the earlier layer).

Reading `image history` is a security habit: it shows exactly which commands built the image, including any `ENV` values baked in. Never put secrets in a build step; the history keeps them (C12-L07 and C12-L18).

### 4.6 Choosing trustworthy base images

Everything you build inherits the base image's contents, vulnerabilities and update schedule. The categories on Docker Hub, from most to least curated:

| Source | What it is | Notes |
|---|---|---|
| **Docker Official Images** | A curated set (`library/...`, such as `postgres`, `node`, `nginx`, `alpine`, `python`) built from public Dockerfiles that Docker reviews | Regularly rebuilt, multi-platform, documented; a good default |
| **Verified Publisher** | Images from commercial vendors vetted by Docker | The badge shows the publisher's identity was verified, not that the content was audited |
| **Docker-Sponsored Open Source** | Open source projects sponsored by Docker | Identity and activity vouched for |
| **Upstream project images** | Published by the project itself, often on GitHub Container Registry (`ghcr.io`) or Quay | Good when the project is reputable; check how it is built |
| **Docker Hardened Images** | Docker's minimal, security-focused images with signed provenance and SBOMs; Docker describes them as free to use | Check the current licence terms and catalogue |
| **Anyone else** | Individual or unknown accounts | Treat as untrusted; read the Dockerfile and history, or do not use |

Questions to ask before depending on an image: Who publishes it, and is the source repository linked? When was it last updated? Is there provenance or a signature? How big is it, and does it include a shell and package manager you do not need? Does its licence allow your use?

### 4.7 The Bitnami catalogue change

For years many teams used Bitnami images and Helm charts for databases, queues and caches. In 2025 the publisher, now part of Broadcom, restructured the catalogue: **versioned Bitnami images were moved to a `bitnamilegacy` namespace where they no longer receive updates, and the free tier was limited to a small set of hardened `latest` images** (the change was announced for late August and applied in late September 2025). Tutorials and manifests that say `image: bitnami/postgresql:16` may now fail to pull or pull unpatched content.

What to do: prefer **official upstream images** (`postgres`, `valkey/valkey`, `rabbitmq`, `redis`), project-maintained Helm charts or operators, or another maintained catalogue. Pointing to `bitnamilegacy` is a temporary stopgap at best, because those images get no security patches. Brewbase uses the upstream images for PostgreSQL, Valkey and RabbitMQ.

### 4.8 Docker Hub pull limits

Docker Hub limits how often images can be pulled, to protect the service. As of this writing (check Docker's current documentation, because policies change): anonymous users are limited to **100 pulls per 6 hours** per IP address (per /64 for IPv6), and authenticated users on the free Personal plan to **200 pulls per 6 hours**; paid plans have higher or no limits. A "pull" counts a manifest request, and layers you already have are not downloaded again. An earlier announcement of much tighter hourly limits (10 and 100 per hour, for April 2025) was **not enforced**; do not plan around it, but do not assume the limits above are permanent either.

Pull limits matter most for CI, where many jobs share one public IP address and can exhaust the anonymous allowance. Remedies: authenticate (`docker login` with a free account or an access token), use a pull-through cache or registry mirror in your own infrastructure, copy the images you depend on into your own registry, or pull from another registry such as GHCR or ECR Public where the publisher offers the image. C12-L16 develops these.

## 5. Architecture and working principles

### 5.1 What a pull really does

When you run `docker pull node:24-alpine`, the client and daemon perform these steps (the distribution API from C12-L03):

1. **Resolve the reference.** `node:24-alpine` becomes `docker.io/library/node:24-alpine`.
2. **Fetch the manifest by tag.** The registry returns an index (or a single manifest).
3. **Choose the platform.** The daemon picks the entry that matches the host (or `--platform`) and fetches that platform's manifest by its digest.
4. **Fetch the config blob**, then compare each layer digest in the manifest with the layers already in the local store.
5. **Download only the missing layers**, in parallel. Layers you already hold are reported as `Already exists`.
6. **Verify and unpack.** Each blob's SHA-256 is checked against its digest; then layers are unpacked into snapshots for overlayfs (C12-L02).
7. **Record the tag locally** and print the digest of what was pulled (`Digest: sha256:...`).

Verification by hash means a corrupted or tampered blob is rejected, but note what it does *not* mean: a matching hash proves you got the bytes the manifest named, not that the publisher is trustworthy or the content is safe. Trust comes from the source (section 4.6), signatures and scanning (C12-L18).

### 5.2 What a tag operation changes locally

`docker tag SOURCE TARGET` does not copy anything. It adds another **name** that points to the same image (same ID, same layers). `docker image ls` then shows two rows with the same IMAGE ID. Removing one name with `docker image rm` removes only that name until the last name is gone. This is also why `docker build -t app:v2 .` for an unchanged build re-uses everything: the build produces the same image and merely attaches a name.

When a tag moves to a different image (a rebuild or a new pull), the old image loses that name and, if no other name points at it, shows as `<none>:<none>`: a **dangling image**. It still occupies disk until you remove it (`docker image prune`).

### 5.3 Where the layers live and how containers use them

On the host each layer is unpacked into a directory under the storage root (with the classic `overlay2` driver, `/var/lib/docker/overlay2/<id>/diff`; with the containerd store, under containerd's snapshotter directory). When a container starts, the runtime builds an overlay mount whose `lowerdir` is the image's layers, top to bottom, and creates a fresh `upperdir` for the container (C12-L02). Ten containers from one image therefore share one copy of the image's layers on disk and differ only by their thin writable layers. `docker system df -v` reports `SHARED SIZE` for exactly this reason: space used by layers shared between images.

### 5.4 Why layer order matters (a preview of C12-L07 and C12-L08)

Because a layer's identity is its content and each build step creates a layer on top of the previous ones, a change in an early step invalidates all the layers after it. A Dockerfile that copies the whole source tree before installing dependencies re-downloads dependencies on every code change. The one-line application change in the introduction that caused a 200 MB download is almost always that pattern. The image history is where you see it.

## 6. Real-world engineering examples

These are illustrative scenarios.

**Reproducible rollback.** A deployment of `orders-api` misbehaves. The release record contains the **digest** of the image that ran last week, so the team redeploys `registry.example.com/brewbase/orders-api@sha256:...` and gets byte-identical content. A rollback by tag would have given them whatever the tag points to now.

**The same tag, a different image.** The CI job rebuilds `orders-api:release` every night. After a failed deploy no one can say which `release` ran in staging on Tuesday. The team switches to unique tags per build (C12-L16) and records digests.

**A surprise 400 MB.** A developer adds one line to a `RUN` step early in the Dockerfile, and every later layer must be rebuilt and re-pushed. The `docker image history` and `dive` views show where the weight is. Reordering steps cuts the push to the changed layers.

**CI hits the pull limit.** Twenty parallel pipeline jobs share a NAT address and exhaust the anonymous Docker Hub allowance by mid-morning, failing with `toomanyrequests`. The platform team logs in with a service credential, adds a pull-through cache, and copies base images into the company registry.

**A deprecated database image.** A manifest written in 2023 references a Bitnami PostgreSQL image. After the catalogue change, new pulls fail or fetch unpatched legacy images. The team replaces it with the official `postgres` image and updates its data directory paths and environment variable names, because the images are not drop-in replacements.

## 7. Technical demonstration

All commands are for **Ubuntu 24.04 with Docker Engine** and need internet access to Docker Hub. Install `jq` (`sudo apt-get install -y jq`) for the JSON steps. Output is typical; digests, sizes and dates vary and are not repeated here. Names starting with `c12-demo` are local only.

### 7.1 Pull and read the references

```bash
docker pull alpine
docker image ls --digests alpine
```

```text
Using default tag: latest
latest: Pulling from library/alpine
<layer id>: Pull complete
Digest: sha256:<64 hex>
Status: Downloaded newer image for alpine:latest
docker.io/library/alpine:latest
REPOSITORY   TAG      DIGEST            IMAGE ID       CREATED   SIZE
alpine       latest   sha256:<64 hex>   <12 hex>       ...       ...
```

Note the full reference in the last line of the pull output: `docker.io/library/alpine:latest`. The `DIGEST` column shows the digest of what was pulled (with the containerd image store the columns can differ slightly; check `docker image ls --help`). Run the same pull again: Docker says `Image is up to date` because the manifest digest did not change.

### 7.2 Inspect the config and the layers

```bash
docker image inspect alpine --format 'os={{.Os}} arch={{.Architecture}} id={{.Id}}'
docker image inspect alpine --format '{{json .RootFS.Layers}}' | jq .
docker image inspect alpine --format '{{json .Config.Cmd}} {{json .Config.Entrypoint}} {{json .Config.Env}}'
docker image history --no-trunc alpine
```

```text
os=linux arch=amd64 id=sha256:<64 hex>
[ "sha256:<diff id of layer 1>" ]
["/bin/sh"] null ["PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"]
IMAGE          CREATED   CREATED BY                                      SIZE      COMMENT
<id|missing>   ...       CMD ["/bin/sh"]                                 0B        buildkit.dockerfile.v0
<id|missing>   ...       ADD alpine-minirootfs-....tar.gz / # buildkit   <size>    buildkit.dockerfile.v0
```

The `RootFS.Layers` list holds **diff IDs** (hashes of the uncompressed layers), the number of layers is the length of that list, and the history shows which steps made layers (steps with size `0B`, such as `CMD`, changed only the config). On an arm64 host `arch` would say `arm64`.

### 7.3 Look at the index and its platforms

```bash
docker buildx imagetools inspect alpine
docker buildx imagetools inspect --raw alpine | jq '.manifests[] | {platform, digest}' | head -n 24
```

```text
Name:      docker.io/library/alpine:latest
MediaType: application/vnd.oci.image.index.v1+json
Digest:    sha256:<index digest>

Manifests:
  Name:      docker.io/library/alpine:latest@sha256:<digest>
  MediaType: application/vnd.oci.image.manifest.v1+json
  Platform:  linux/amd64
  ...
```

The top `Digest` is the **index digest**; each `Manifests` entry shows a **platform manifest digest**. Entries with platform `unknown/unknown` (if present) are attestations. This command queries the registry and does not pull the image (it counts toward pull limits like any manifest request).

### 7.4 Pull by digest

Take the index digest from the previous step and use it. The shell variable avoids copying 64 characters by hand:

```bash
DIGEST=$(docker buildx imagetools inspect alpine | awk '/^Digest:/ {print $2}')
echo "$DIGEST"
docker pull "alpine@${DIGEST}"
docker run --rm "alpine@${DIGEST}" cat /etc/alpine-release
docker image ls --digests alpine
```

The pull prints `Digest: sha256:...` equal to `$DIGEST`: you got exactly that content. In `docker image ls --digests` the same image now appears under the tag `latest` and under `<none>` for the digest reference; they are one image with two names. If a tag-plus-digest reference like `alpine:3@sha256:...` is used, the digest decides.

### 7.5 Show that a tag can move

```bash
mkdir -p ~/c12-tag && cd ~/c12-tag
printf 'FROM alpine\nRUN echo one > /version\n' > Dockerfile
docker build -q -t c12-demo:stable .
docker image inspect c12-demo:stable --format 'first id: {{.Id}}'
sed -i 's/one/two/' Dockerfile
docker build -q -t c12-demo:stable .
docker image inspect c12-demo:stable --format 'second id: {{.Id}}'
docker image ls --filter dangling=true
docker run --rm c12-demo:stable cat /version
```

```text
first id: sha256:<hash A>
second id: sha256:<hash B>        (different)
REPOSITORY   TAG       IMAGE ID   ...
<none>       <none>    <12 hex of A>   ...
two
```

The tag `c12-demo:stable` now points to a different image, and the first image is dangling. Anyone who referenced `c12-demo:stable` got different content before and after, which is exactly the "same tag, different image" problem, and the reason deployments pin digests.

### 7.6 Layer sharing and re-tagging

```bash
docker tag alpine c12-demo:copy
docker image ls --format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}' | grep -E 'alpine|c12-demo'
docker image inspect alpine c12-demo:stable --format '{{.RepoTags}} layers={{len .RootFS.Layers}}'
docker image inspect alpine c12-demo:stable --format '{{json .RootFS.Layers}}' | jq -c .
docker system df -v | sed -n '/Images space usage/,/Containers space usage/p' | head -n 12
```

The re-tagged `c12-demo:copy` and `alpine` show the **same image ID**: a tag is just a name. The derived image `c12-demo:stable` has one more layer than `alpine` (the `RUN` step) and its first layers are the **same diff IDs** as alpine's. `docker system df -v` lists the images with `SHARED SIZE` and `UNIQUE SIZE` columns, which show how much of each image is shared with others. Total disk use is less than the sum of the image sizes.

### 7.7 Walk the layers with dive

dive is a separate program. One way to install it on Ubuntu is to download the `.deb` package for your architecture from the project's GitHub releases page and install it with `sudo apt-get install ./dive_*_linux_amd64.deb`. Alternatively run it as a container, noting that you hand it the Docker socket and therefore root-equivalent access (C12-L01):

```bash
dive alpine
# or, without installing:
docker run --rm -it -v /var/run/docker.sock:/var/run/docker.sock wagoodman/dive alpine
CI=true dive c12-demo:stable      # non-interactive: prints efficiency and wasted space
```

In the interactive view use the arrow keys to select a layer on the left and Tab to switch to the file tree on the right; the tree shows what that layer added (green), modified or removed (red). The non-interactive `CI=true` run prints an image efficiency score and the wasted bytes. For a tiny image like alpine the numbers are small; the tool earns its keep on large application images.

### 7.8 Check your pull allowance

Docker documents a test repository that returns rate-limit headers without consuming a pull (a HEAD request does not count):

```bash
TOKEN=$(curl -s "https://auth.docker.io/token?service=registry.docker.io&scope=repository:ratelimitpreview/test:pull" | jq -r .token)
curl -s --head -H "Authorization: Bearer $TOKEN" https://registry-1.docker.io/v2/ratelimitpreview/test/manifests/latest | grep -i ratelimit
```

```text
ratelimit-limit: <limit>;w=<window seconds>
ratelimit-remaining: <remaining>;w=<window seconds>
```

The limit and window are the policy that applies to your IP address or account right now, which is the number to trust over any article, this lesson included. Cleanup: remove only what you created: `docker image rm c12-demo:copy c12-demo:stable`, then the dangling first build by its ID (the `<12 hex of A>` shown above), and `rm -rf ~/c12-tag`. Avoid `docker image prune` on a shared host, because it removes every dangling image, not just yours.

## 8. Hands-on lab

**C12-LAB05: Take an image apart** (tier: local-containers, free, about 45 to 60 minutes). Full instructions: `labs/LAB05_Take_An_Image_Apart/README.md`.

Summary: in **Part A** (offline, Python 3 only) you normalise seven image references by hand and check them with a small reference parser. In **Part B** (Docker host) you pull `node:24-alpine`, read its index to find the amd64 and arm64 manifest digests, pull by digest, count the layers, build a derived image and prove it shares its base layers, and prove that a re-tagged image is the same image. You record the results in `answers.txt` and explain them in `explain.md`. `check.sh` recomputes Part A and, if Docker is available, verifies the layer claims against the live images.

Quick start (Bash):

```bash
cd labs/LAB05_Take_An_Image_Apart
bash setup.sh        # creates ~/c12-lab05 with refs.txt (the references) and an answers.txt template
# Part A: normalise the references; Part B: follow the README with Docker
bash check.sh        # PASS/FAIL lines (SKIP for Part B without Docker)
bash cleanup.sh
```

**Honest status:** Part A (the reference parser, its self-test and the Part A checks) was run and verified offline. Part B (pulls, `imagetools`, `docker image inspect`, layer counts) was **not** run by the author because there was no Docker host; the commands follow the documented behaviour. The lab uses `node:24-alpine`; if the tag no longer exists, set `NODE_IMAGE` to the current Node.js LTS Alpine tag. `REQUIRE_DOCKER=1` turns a skipped Part B into a failure.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `toomanyrequests: You have reached your pull rate limit` | Anonymous or free pull allowance used up | `docker login`, wait for the window, use a mirror or cache; check headers as in section 7.8 |
| `manifest unknown` / `not found` | Wrong tag, tag removed, or a digest from another repository | Check the tag on the registry; copy the digest from `imagetools inspect` of the same repository |
| `no matching manifest for linux/arm64/v8 in the manifest list entries` | The image has no build for your platform | Choose another image or tag; use `--platform` only if you can emulate |
| `exec format error` when running | You pulled an image for a foreign architecture | Pull the native platform, or enable QEMU/binfmt emulation |
| Two different digests for "the same" image | One is the index digest, the other a platform manifest digest | Compare like with like; `imagetools inspect` shows both |
| A pinned digest no longer pulls | The publisher deleted that image from the registry | Mirror the images you depend on; refresh pins regularly |
| `docker image ls` shows `<none>` repository | Dangling image after a tag moved, or a digest-only pull | `docker image ls --digests`; remove with `docker image rm` |
| Image looks large but `docker system df` shows less | Layers are shared between images | Read `SHARED SIZE` and `UNIQUE SIZE` with `docker system df -v` |
| An old tutorial's `bitnami/...` image will not pull | Bitnami catalogue change (2025) | Use the official upstream image and adapt its environment variables |
| dive cannot read the image | The image is not in the local store, or the socket is not accessible | Pull it first; run dive as a user who can use Docker |

**Debugging method.** For any image problem ask three questions in order: *what exactly is this reference* (registry, repository, tag, digest; `docker image inspect`), *what platform is it* (`Architecture`, `Os`), and *where did the content come from* (`docker image history --no-trunc`, `imagetools inspect`). Most pull failures are wrong reference, wrong platform or rate limits; most "it behaved differently" reports are a moved tag.

## 10. Best practices

- **Know what a reference means** before you use it: registry, repository, tag and digest, with defaults spelled out in your head.
- **Never rely on `latest`** in anything that matters; use explicit version tags in development and **tag plus digest** for production, refreshed by automation.
- **Record digests** in release records, so you can redeploy and audit exact content.
- **Prefer Docker Official Images, verified publishers and reputable upstream images**; read the Dockerfile or history of anything else, or avoid it.
- **Do not depend on the Bitnami catalogue** for new work; use upstream images or maintained charts.
- **Mind pull limits:** authenticate in CI, run a pull-through cache, and mirror critical base images.
- **Inspect before you trust:** `image history --no-trunc` and `dive` show what is in the image and what wasted space it carries.
- **Never put secrets in build steps or `ENV`:** they remain in the history of every layer that follows.
- **Prune dangling images** deliberately; do not wipe a shared host's images blindly.

## 11. Knowledge check

Answers are in `exercises/L05_answers.md`.

1. **(Multiple choice)** For the reference `postgres:18@sha256:<hash>`, which statement is true?
   a) The tag decides which image is pulled  b) The digest decides which image is pulled  c) Docker pulls both and keeps the newer  d) The reference is invalid

2. **(Multiple choice)** Which of these is only a tag, with no special meaning of "newest"?
   a) `sha256:abcd...`  b) `latest`  c) `library`  d) `docker.io`

3. **(Conceptual)** Explain the difference between a layer digest and a diff ID, and why two images from the same base only store the base layers once.

4. **(Conceptual)** Describe the chain from `node:24-alpine` to a layer blob, naming the index, manifest, config and layers, and say what `--platform linux/arm64` changes.

5. **(Calculation/reference)** Expand `grafana/grafana` and `ghcr.io/acme/orders:v3` into registry, repository, tag and digest. Then say which reference is pulled for `postgres:18@sha256:<hash>`.

6. **(Scenario)** The CI pipeline built `orders-api` on `node:24-alpine`, and a rebuild a week later behaves differently with no code change. Explain why, and give two ways to make builds reproducible.

7. **(Scenario)** A teammate wants to use `someuser/redis-fast:latest` from Docker Hub because it "is faster". List five checks you would make before accepting it, and what you would use instead.

8. **(Practical)** Write the commands that (a) print the index digest of `alpine` without pulling it, (b) pull `alpine` by that digest, and (c) show that `alpine` and a re-tagged copy `copy:1` are the same image.

9. **(Scenario)** Your CI fails with `toomanyrequests` at 10:00 every weekday. Explain the likely cause and give three remedies.

## 12. Practical assignment

**Scenario.** Before the Brewbase team standardises its base images, the platform lead asks you to prove you can read an image reference, find exactly what an image contains, and justify the choice of base images.

**Requirements.**

1. Complete **C12-LAB05** Part A: `answers.txt` contains the correct `registry|repository|tag|digest` normalisation for all seven references in `refs.txt`, matching the checker's parser.
2. Part B (if you have Docker): `answers.txt` records the index digest and the amd64 and arm64 manifest digests of `node:24-alpine`, the layer count of the amd64 image, the number of extra layers in your derived image, the number of layers it shares with its base (all of the base's layers), and whether a re-tag gives the same image ID.
3. `explain.md` (120 to 220 words) says why two tags can resolve to the same content, why a digest is immutable, and which reference form you would use in the Brewbase production Dockerfile and why.
4. `explain.md` also lists three criteria you would use to accept a new base image, and states what Brewbase should use instead of a Bitnami PostgreSQL image.
5. `bash check.sh` prints PASS for every check it runs; Part B checks may be SKIP only if Docker is unavailable. Cleanup passes `check.sh --cleaned`.

Acceptance: all checks pass and `explain.md` correctly distinguishes mutable tags from immutable digests. Hints: `exercises/L05_hints.md`. Reference solution: `exercises/L05_solution.md`.

## 13. Lesson summary

- A reference is `[registry/][namespace/]repository[:tag][@sha256:digest]`. Defaults: `docker.io`, `library/`, `latest`. If a digest is present, it decides.
- An image is an index (optional) pointing to per-platform manifests; a manifest names one config and ordered layers. Everything is addressed by SHA-256.
- Layers are content-addressed tar diffs, shared between images and never modified. The layer digest is of the compressed blob; the diff ID is of the uncompressed tar. A container adds a writable layer on top.
- `docker tag` adds a name, not a copy. A moved tag leaves a dangling image.
- Tags are mutable and `latest` is only a tag; digests are immutable. Pin tag plus digest for production and refresh deliberately.
- Inspect with `docker image ls --digests`, `inspect`, `history --no-trunc`, `buildx imagetools inspect`, `docker save` and dive.
- Choose Docker Official, verified, sponsored or reputable upstream images (and consider Docker Hardened Images); avoid unknown publishers. Bitnami's versioned images moved to unpatched `bitnamilegacy` in 2025; use upstream images.
- Docker Hub limits pulls (100 per 6 hours anonymous, 200 per 6 hours free authenticated at the time of writing; the tighter hourly limits were never enforced). Authenticate, cache and mirror.

**Next:** C12-L06 turns to diagnosis: a repeatable method for containers that crash, exit or hang.

## 14. Further learning

All optional.

- **dive** (Alex Goodman, open source): explore layers and wasted space in a terminal. https://github.com/wagoodman/dive
- **Docker documentation** (Docker Inc.): image, registry and Docker Hub usage and limit pages. https://docs.docker.com/
- **Distroless container images** (Google): minimal runtime images, a useful comparison when choosing bases. https://github.com/GoogleContainerTools/distroless
- **Docker: Building best practices** (Docker Inc.): guidance on base images, pinning and layer order. https://docs.docker.com/build/building/best-practices/
