---
id: C12-L09
course: C12
module: C12-M3
title: BuildKit and Buildx - multi-platform builds, bake and build checks
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C12-L08]
environment: local-containers
cost: "Free. Public images only; no accounts and no paid services."
tools: ["Docker Engine with the Buildx plugin on Ubuntu 24.04", "Bash", "A local registry container (registry:2)"]
diagrams: []
labs: [C12-LAB09]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# BuildKit and Buildx - multi-platform builds, bake and build checks

## 1. Lesson introduction

Brewbase is about to run on two kinds of machines. The developers' newer laptops and a few cheap cloud instances use ARM processors (`arm64`), while the staging servers use the common PC architecture (`amd64`). A container image contains compiled code for one architecture, so an image built on an `amd64` server fails on an `arm64` laptop with `exec format error`, which you met in lesson L06. The team could publish two tags, `orders-api-arm` and `orders-api-amd`, and ask everyone to pick the right one. That is fragile. The better solution is a single tag whose manifest points at one image per architecture, so every machine pulls the right one automatically.

Producing that takes tools beyond a plain `docker build`: a builder that can target several platforms, a way to describe many images in one file instead of long command lines, a way to share build caches with CI runners, and a way to catch Dockerfile mistakes before they ship. All of these live in **BuildKit**, the build engine behind `docker build`, and **Buildx**, the Docker CLI plugin that exposes its full features.

In this lesson you create a Buildx builder, build one image for two architectures, compare three ways of handling the foreign architecture (emulation, cross-compilation, native nodes), describe several images in a `docker-bake.hcl` file, run Dockerfile **build checks** and fix what they report, and learn where cache export, heredocs and attestations fit.

**The problem this lesson solves:** a single-architecture, hand-typed build does not scale to mixed hardware or to CI. Buildx and bake produce one multi-platform image from one reviewed file, and build checks catch Dockerfile problems early.

## 2. Prerequisites

- C12-L08: multi-stage builds, the build cache, cache and secret mounts.
- C12-L06 (the `exec format error` symptom) and basic registry ideas: images are identified by `registry/name:tag`, and a tag can point at a **manifest list** (an index) that references several per-platform images.
- Docker Engine with the Buildx plugin (`docker buildx version` prints a version). Without Docker you can read the lesson and run the lab's static checks.

**Self-check:**

1. What does `docker image inspect -f '{{.Architecture}}' IMAGE` tell you? (The CPU architecture the image's binaries were built for.)
2. What is a registry? (A server that stores and serves images by name and tag.)
3. Why is a cache mount not a substitute for cache export in CI? (A mount lives on the builder that ran the build; a fresh runner has none.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a Buildx builder and produce a multi-platform image for `linux/amd64` and `linux/arm64`.
2. Compare QEMU emulation, cross-compilation and native builder nodes for multi-platform builds.
3. Define several image targets in a `docker-bake.hcl` file and build them with one command.
4. Run Dockerfile build checks and fix the warnings they report.

## 4. Conceptual explanation

### 4.1 BuildKit, Buildx and builders

**BuildKit** is the engine that executes builds. It reads a Dockerfile (through a *frontend*), builds a graph of steps, runs independent steps in parallel, manages the cache and writes the result. **Buildx** is the CLI plugin (`docker buildx ...`) that talks to BuildKit with all its options. In current Docker Engine, `docker build` is simply an alias for `docker buildx build`, so everything you did before already used BuildKit. What Buildx adds is the ability to create and choose **builders**.

A **builder** is a BuildKit instance plus the way Docker reaches it. The **driver** decides how it runs:

| Driver | What it is | Capabilities |
|---|---|---|
| `docker` | The BuildKit built into the Docker daemon | Simple, shares the daemon's image store; limited exporters, and multi-platform output depends on the image store in use |
| `docker-container` | BuildKit running in its own container, started by Buildx | Multi-platform builds, all cache backends, more output types. The usual choice for CI and for this lesson |
| `kubernetes` | BuildKit pods in a cluster | Builds inside a cluster, scaling out |
| `remote` | A BuildKit daemon you already run elsewhere | Shared build servers |

Commands: `docker buildx ls` lists builders and their nodes and platforms; `docker buildx create --name lab --driver docker-container --use` creates one and makes it current; `docker buildx inspect --bootstrap` starts it and prints what it supports; `docker buildx rm lab` removes it.

### 4.2 Platforms and the two images in a tag

A **platform** is an operating system and architecture, written `os/arch` (`linux/amd64`, `linux/arm64`, sometimes with a variant such as `linux/arm/v7`). A multi-platform build produces one image per requested platform and an **image index** (manifest list) that maps platforms to images. When a machine runs `docker pull orders-api:1.0`, the client asks the registry for the index and picks the entry that matches its own platform. The user sees one tag; the registry stores several images.

```bash
docker buildx build --platform linux/amd64,linux/arm64 -t localhost:5001/orders-api:lab --push .
docker buildx imagetools inspect localhost:5001/orders-api:lab
```

`docker buildx imagetools inspect` prints the index and lists each platform's manifest. This is the check the lab uses.

**Where the result goes** is controlled by the output option:

- `--push` sends the image (index and all platform images) to a registry. This is the normal way to publish a multi-platform result.
- `--load` imports the result into the local Docker image store. With the classic image store only **one** platform can be loaded at a time, so combining `--load` with two platforms fails; use one platform per `--load`, or push. Newer Docker installations that use the containerd image store can hold a multi-platform index locally, so the behaviour depends on your setup; check `docker info` if unsure.
- `--output type=oci,dest=image.tar` writes an OCI image layout archive to a file, useful for offline transfer and scanning.
- `--output type=local,dest=./out` writes the final filesystem to a directory instead of making an image, for example to extract a compiled binary.

### 4.3 Three ways to build for a foreign architecture

Suppose the builder machine is `amd64` and you want `arm64` too. The build must run `arm64` code (or produce it) somehow. Three approaches:

**1. QEMU emulation.** The Linux kernel can be taught (through `binfmt_misc`) to run foreign binaries with the QEMU emulator transparently. A one-time privileged command registers the emulators: `docker run --privileged --rm tonistiigi/binfmt --install arm64`. After that, `RUN` steps for the foreign platform just work, because every foreign-architecture process is emulated. It needs no changes to the Dockerfile, which is its great strength. The costs: emulated code is much slower than native (how much depends on the workload; compiling is heavy), some programs crash or behave differently under emulation, and the registration needs privileged access on the build host.

**2. Cross-compilation.** Run the *compiler* natively on the build machine and have it *produce* code for the target. In a Dockerfile you pin the build stage to the builder's architecture with `FROM --platform=$BUILDPLATFORM` and use the target values to tell the compiler what to produce. Only the final stage uses the target platform, and it contains no foreign `RUN` steps, so nothing needs emulating. This is fast, but it needs a toolchain that can cross-compile. Go, Rust and .NET can. Languages with native extensions (Python packages with C code, Node.js modules compiled with `node-gyp`) are harder.

**3. Native builder nodes.** A builder can have several **nodes**, each on its own machine; Buildx sends each platform to a node with the matching architecture, so `arm64` work runs on a real `arm64` machine. The results are the fastest and the most faithful, at the price of owning or renting hardware and connecting it (for example with an SSH or remote endpoint).

| | QEMU | Cross-compile | Native nodes |
|---|---|---|---|
| Dockerfile change | None | Yes (`BUILDPLATFORM`, target flags) | None |
| Speed for the foreign arch | Slowest | Near native | Native |
| Fidelity to real hardware | Good, with rare differences | Same code, different build host | Exact |
| Extra requirement | Privileged `binfmt` registration | A cross-capable toolchain | Hardware per architecture |

A good default is: cross-compile when the language supports it (the .NET `inventory-api` does), use QEMU for the rest, and add native nodes when emulation becomes the bottleneck. The lab measures the difference for the .NET image on your machine, and you should report your own numbers, not an expected ratio.

### 4.4 Platform build arguments

BuildKit provides automatic build arguments that tell the Dockerfile which platform is which:

| Argument | Meaning |
|---|---|
| `BUILDPLATFORM`, `BUILDOS`, `BUILDARCH` | The platform of the machine running the build |
| `TARGETPLATFORM`, `TARGETOS`, `TARGETARCH`, `TARGETVARIANT` | The platform the image is being built **for** |

They are predefined but must be **declared** in the stage that uses them: write `ARG TARGETARCH` after the `FROM`. `FROM --platform=$BUILDPLATFORM` can use `BUILDPLATFORM` without declaring it, because it is in the global scope for `FROM`. The lab's cross-compiling Dockerfile uses `TARGETARCH` to pick the architecture for `dotnet publish`. A small adaptation is needed there: Docker names the 64-bit PC architecture `amd64` while .NET calls it `x64`, so the Dockerfile maps one to the other. Similar mismatches exist elsewhere (Go uses `GOARCH=amd64`, Rust uses target triples), so always check the names the tool expects.

### 4.5 Bake: many images from one file

Long `docker buildx build` command lines are hard to review and impossible to share consistently. **Bake** reads a declarative file, `docker-bake.hcl` (HCL, the same configuration language that Terraform uses; JSON and Compose files are also supported), and builds everything it describes:

```hcl
variable "REGISTRY" {
  default = "localhost:5001"
}

variable "TAG" {
  default = "lab"
}

group "default" {
  targets = ["orders-api", "inventory-api"]
}

target "_common" {
  platforms = ["linux/amd64", "linux/arm64"]
}

target "orders-api" {
  inherits   = ["_common"]
  context    = "./orders-api"
  dockerfile = "Dockerfile"
  tags       = ["${REGISTRY}/orders-api:${TAG}"]
}

target "inventory-api" {
  inherits   = ["_common"]
  context    = "./inventory-api"
  dockerfile = "Dockerfile"
  tags       = ["${REGISTRY}/inventory-api:${TAG}"]
}
```

- A **target** is one build: context, Dockerfile, tags, platforms, build arguments, cache settings and more.
- A **group** is a named list of targets built together; the group named `default` is built when you name no target.
- A **variable** has a default and can be overridden from the environment (`TAG=1.2.0 docker buildx bake`), which is how CI passes a version.
- **`inherits`** copies settings from another target. A target whose name starts with an underscore is a template by convention and is not built by itself.
- Settings can be overridden on the command line with `--set orders-api.platform=linux/amd64`.

Useful commands: `docker buildx bake --print` shows the fully resolved configuration as JSON **without building** (use it to review a change); `docker buildx bake` builds the default group; `docker buildx bake --push` also pushes; `docker buildx bake orders-api` builds one target. Bake builds targets in parallel and shares the work between them, which is another reason to prefer it over two separate commands.

### 4.6 Exporting and importing the cache for CI

On your laptop the builder keeps its cache between builds. A CI runner is often a fresh machine, so every build starts cold unless the cache is saved somewhere and restored. Buildx can **export** the cache after a build (`--cache-to`) and **import** it before the next (`--cache-from`). The backends you will meet:

| Backend | Example | Notes |
|---|---|---|
| `local` | `--cache-to type=local,dest=/tmp/bc --cache-from type=local,src=/tmp/bc` | A directory. Easy to persist with a CI cache feature. Needs the `docker-container` driver |
| `registry` | `--cache-to type=registry,ref=localhost:5001/orders-api:buildcache,mode=max` | Stores the cache as an image in a registry. Works across runners |
| `inline` | `--cache-to type=inline` | Embeds a small cache in the image itself, so `--cache-from` can use the image tag. Only the final image's layers; simplest, least complete |
| CI-specific | `type=gha` and others | Backends for particular CI systems; covered in the CI/CD course (C11) |

`mode=min` (the default) exports only the layers of the final image; `mode=max` exports the layers of **all** stages, which is what you want for a multi-stage build where the expensive steps are in the build stage. Cache for a registry or directory is data like any other: it can grow, and it should be cleaned up by policy. The cache stores build **results**, so treat its location with the same care as the images (a cache can contain whatever the build produced).

### 4.7 Dockerfile build checks

Since BuildKit added **build checks**, the builder can lint a Dockerfile: it parses the file, evaluates it and reports warnings about patterns that are legal but likely wrong, without running the build.

```bash
docker build --check .
```

Each warning has a **rule name** and a link to its explanation. The rules you will meet in the lab include:

| Rule | Complains about | Fix |
|---|---|---|
| `FromAsCasing` | `FROM image as build` where `FROM` is upper case and `as` is not | Write `AS` in upper case |
| `MaintainerDeprecated` | The old `MAINTAINER` instruction | Use `LABEL org.opencontainers.image.authors=...` |
| `LegacyKeyValueFormat` | `ENV KEY value` without `=` | Write `ENV KEY=value` |
| `WorkdirRelativePath` | `WORKDIR app` with no earlier absolute `WORKDIR` | Use an absolute path |
| `JSONArgsRecommended` | Shell-form `CMD node server.js` | Use exec form `CMD ["node", "server.js"]` |
| `UndefinedVar` | `$NAME` used but never defined by `ARG` or `ENV` | Define it, or fix the typo |
| `SecretsUsedInArgOrEnv` | `ARG` or `ENV` names that look like secrets (token, password) | Use a secret mount |

The list grows between versions, and the exact wording of the messages varies, so use `docker build --check` on your own Docker version as the authority. You can make checks part of the file with a directive on the first lines: `# check=error=true` turns warnings into a failed build, and `# check=skip=RuleName` silences a rule you have decided to accept. In CI, run `docker build --check` (or `docker buildx bake --check`) as a cheap early job: it needs no network access for the base image in most cases and fails fast.

### 4.8 Syntax directive and heredocs

The first line `# syntax=docker/dockerfile:1` selects the Dockerfile **frontend** image the builder uses to parse the file. With the `1` tag you get the latest stable 1.x features (such as `--mount`, `COPY --chmod`, heredocs and checks) even on a slightly older Docker Engine, because the frontend is pulled as an image. Pin a specific version (`1.9`) if you need reproducible parsing.

**Heredocs** let a `RUN` or `COPY` carry a multi-line script without a chain of `&&` and backslashes:

```dockerfile
RUN <<EOF
set -eu
apt-get update
apt-get install -y --no-install-recommends ca-certificates
rm -rf /var/lib/apt/lists/*
EOF

COPY <<EOF /etc/app/app.conf
mode=production
EOF
```

The block is one instruction (one layer), with real newlines, so the script stays readable. Start the script with `set -eu` so that the first failing command stops the step.

### 4.9 Provenance and SBOM attestations

Buildx can attach **attestations** to an image: metadata documents stored next to the image in the index. A **provenance** attestation records how the image was built (source, builder, parameters), and an **SBOM** (software bill of materials) lists the packages inside. You request them with `--provenance=mode=max` and `--sbom=true`. In recent Buildx versions a minimal provenance attestation is added by default for pushed images built by the `docker-container` driver, which is why some registries show an extra platform entry labelled `unknown/unknown`: that entry *is* the attestation, not a broken image. How to consume, verify and sign attestations is part of the supply-chain security course (C21); here you only need to recognise them.

## 5. Architecture and working principles

### 5.1 What happens in a multi-platform build

1. Buildx sends the build to the selected builder with a list of platforms.
2. For each platform BuildKit solves the Dockerfile as a separate graph. Stages marked `--platform=$BUILDPLATFORM` run once for the builder's own platform and are shared between the platform builds; their output (a compiled artifact) is then copied into each target.
3. `RUN` steps that must execute **on** the target platform run natively if a node of that architecture exists, or under QEMU if the emulator is registered, or fail with `exec format error` if neither applies.
4. Each platform's layers are exported, and the exporter writes an **image index** that lists the platform images.
5. With `--push`, BuildKit uploads layers and the index; without it the image stays in the builder's cache (the default `docker-container` driver does not load into the Docker image store).

This explains the lab's measurement. In the emulated build, the SDK stage runs as an `arm64` container under QEMU, so the compiler itself is emulated. In the cross-compiled build, the SDK stage is `amd64` (the builder's platform) and *produces* `arm64` output, so only the tiny runtime stage touches the foreign platform and it executes no commands. The time difference, which you measure yourself, comes from that.

### 5.2 A local registry as a build target

A registry is needed to hold a multi-platform result, and you do not need an account for one. The lab runs the public `registry:2` image on `127.0.0.1:5001`. The `docker-container` builder runs in its own container, so it must be able to reach the registry on the host; the lab creates it with `--driver-opt network=host` so `localhost:5001` means the same thing to the builder as to you. Pushing to a plain-HTTP registry on `localhost` is accepted by default; for other hostnames you would have to mark the registry as insecure in the builder's configuration, which is a decision you should make deliberately. Port 5001 avoids the 5000 that the Brewbase inventory service uses.

## 6. Real-world engineering examples

All of these are illustrative scenarios, not measurements of real companies.

**Example 1: the Apple-silicon laptop (scenario).** A team of developers move to `arm64` laptops while CI and production stay on `amd64`. Images built locally and pushed run on neither production nor on a colleague's machine of the other type. The team switches the pipeline to publish a multi-platform tag built by one `docker buildx bake --push`, and developers can now pull the same tag on any machine. They also add `docker build --check` as a first CI job.

**Example 2: the emulation bottleneck (scenario).** A pipeline builds a .NET image for two architectures under QEMU and takes much longer than the single-platform build, making developers skip the multi-platform job. Rewriting the build stage to cross-compile with `FROM --platform=$BUILDPLATFORM` removes the emulated compile; the pipeline becomes acceptable again. For a Python service with native wheels, the team keeps QEMU but exports the cache to a registry so only changed steps are repeated.

**Example 3: the bake file as the build's single source of truth (scenario).** Three services had three CI scripts with slightly different tags and flags. Moving them to one `docker-bake.hcl` with a shared `_common` target made a change to the platforms a one-line pull request that every service picked up. `docker buildx bake --print` in CI attached the resolved configuration to the pull request so reviewers could read what would actually run.

**Example 4: the warning that was right (scenario).** `docker build --check` reports `UndefinedVar` for `COPY package.json $APP_DIR/` in a Dockerfile where the variable is spelled `APP_HOME` in the `ENV` line. Without the check the copy would go to the wrong directory, and the build would succeed. The cost of the check is one command; the cost of the bug was a deployed image that could not find its files.

## 7. Technical demonstration

Commands are for **Ubuntu 24.04 with Docker Engine and Buildx** and, for the registry steps, an architecture of either kind. Output blocks are **illustrative** (shape, not captured values). **Nothing in this section was run on the authoring machine**, which had no Docker; the bake file and the Dockerfile checks in the lab were validated only by static text checks. Treat the commands as a procedure to execute and the outputs as a guide to what to look for.

### 7.1 Builder and registry

```bash
docker run -d --name c12-registry -p 127.0.0.1:5001:5000 registry:2
docker run --privileged --rm tonistiigi/binfmt --install arm64,amd64
docker buildx create --name lab --driver docker-container --driver-opt network=host --use
docker buildx inspect --bootstrap
```

`binfmt --install` registers the QEMU emulators (it is a no-op for the host's own architecture and needs `--privileged`, which is why you only run it on machines you control). The builder is created with host networking so it can reach the registry. `inspect --bootstrap` starts the builder and prints its details.

```text
Name:          lab
Driver:        docker-container
...
Platforms:     linux/amd64, linux/amd64/v2, linux/arm64, linux/arm/v7, ...
```

The `Platforms` line lists what the builder can now build, including the emulated ones. The exact list depends on the host and the emulators installed.

### 7.2 One image, two architectures

From a folder with a Dockerfile (for example the lab's `orders-api`):

```bash
docker buildx build --platform linux/amd64,linux/arm64 -t localhost:5001/orders-api:lab --push .
docker buildx imagetools inspect localhost:5001/orders-api:lab
```

```text
Name:      localhost:5001/orders-api:lab
MediaType: application/vnd.oci.image.index.v1+json
Manifests:
  Name:      localhost:5001/orders-api:lab@sha256:...
  Platform:  linux/amd64
  Name:      localhost:5001/orders-api:lab@sha256:...
  Platform:  linux/arm64
```

One tag, one index, two platform images. If you see only your own platform, the builder or the `--platform` list was not what you intended.

### 7.3 Bake the whole set

With the `docker-bake.hcl` from section 4.5 in the current directory:

```bash
docker buildx bake --print            # review; no build happens
docker buildx bake --push             # build and push the default group
TAG=0.2.0 docker buildx bake --push   # override the variable
```

`--print` shows each target as JSON with its resolved tags and platforms. The second command builds both services in parallel. The third demonstrates a variable from the environment.

### 7.4 Compare emulated and cross-compiled builds

Time the same build once with each Dockerfile and compare the elapsed times on your machine:

```bash
time docker buildx build --platform linux/arm64 --no-cache -f Dockerfile.emulated .   # SDK stage runs under QEMU on an amd64 host
time docker buildx build --platform linux/arm64 --no-cache -f Dockerfile .            # SDK stage runs natively, cross-compiles
```

Record both numbers and the machine in the lab's `results.csv`. On an `arm64` host, swap the platform to `linux/amd64` so the foreign architecture is the one being targeted. Do not compare your result with someone else's; compare the two on your own machine.

### 7.5 Build checks

Save this as `Dockerfile` in a scratch folder:

```dockerfile
FROM node:26-alpine as base
MAINTAINER brewbase <dev@example.invalid>
ENV APP_HOME /app
WORKDIR app
COPY package.json $APP_DIR/
CMD node server.js
```

```bash
docker build --check .
```

```text
WARNING: FromAsCasing - https://docs.docker.com/go/dockerfile/rule/from-as-casing/
WARNING: MaintainerDeprecated - ...
WARNING: LegacyKeyValueFormat - ...
WARNING: WorkdirRelativePath - ...
WARNING: UndefinedVar - ...
WARNING: JSONArgsRecommended - ...
```

The order, the count and the wording depend on your Buildx version; use the ones your build prints. Fix each (the table in section 4.7 gives the fix) and run the check until it prints nothing. The corrected file:

```dockerfile
FROM node:26-alpine AS base
LABEL org.opencontainers.image.authors="brewbase <dev@example.invalid>"
ENV APP_HOME=/app
WORKDIR /app
COPY package.json $APP_HOME/
CMD ["node", "server.js"]
```

### 7.6 Clean up

```bash
docker buildx rm lab
docker rm -f c12-registry
```

## 8. Hands-on lab

**C12-LAB09: One bake file, two services, two architectures** (tier: local-containers, free, about 75 to 100 minutes). Full instructions: `labs/LAB09_One_Bake_File_Two_Services_Two_Architectures/README.md`.

Summary: you write a bake file that builds the Brewbase `orders-api` and `inventory-api` stand-ins for `linux/amd64` and `linux/arm64` and pushes them to a local registry, compare the emulated and the cross-compiled build time for the .NET image on your machine, and fix every warning that `docker build --check` reports for a Dockerfile seeded with six problems. Success: `docker buildx imagetools inspect` shows both platforms for both images.

Quick start (Bash on Linux with Docker Engine and Buildx):

```bash
cd labs/LAB09_One_Bake_File_Two_Services_Two_Architectures
bash setup.sh        # creates ~/c12-lab09 with both services, their Dockerfiles, lint/ and results.csv
# start the registry, create the builder, write ~/c12-lab09/docker-bake.hcl, fix ~/c12-lab09/lint/Dockerfile
bash check.sh        # PASS/FAIL/SKIP lines; exits non-zero if anything fails
```

`solution.sh` writes the reference bake file and fixed Dockerfile and, if Docker is available, runs the registry, builder, timings and the push. `cleanup.sh` removes the registry, the builder and the folder. Without Docker, `check.sh` runs the static checks on the bake file, the cross-compile pattern and the lint Dockerfile only; `solution.sh` then writes clearly marked **illustrative placeholder** timings so the structure check can pass.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `multiple platforms feature is currently not supported for docker driver` | The default `docker` driver cannot build multi-platform images (with the classic image store) | Create a `docker-container` builder and use it |
| `--load` fails for two platforms | The classic image store holds one platform per tag | Use `--push` or `type=oci`, or load one platform at a time |
| `exec format error` during a foreign-platform `RUN` | No emulator registered and no native node | Install the QEMU emulators (`tonistiigi/binfmt`) or cross-compile |
| Push to `localhost:5001` fails with connection refused from the builder | The builder container cannot see the host's port | Create the builder with `--driver-opt network=host` |
| `http: server gave HTTP response to HTTPS client` | A registry on a non-localhost name over HTTP | Use `localhost`, or deliberately configure the registry as insecure for the builder |
| `unknown/unknown` platform in the registry | An attestation manifest, not a broken image | Expected with provenance or SBOM attestations; ignore or disable with `--provenance=false` |
| `dotnet publish -a amd64` error about an unknown architecture | .NET names the 64-bit PC architecture `x64` | Map `amd64` to `x64`, as the lab Dockerfile does |
| Bake builds a template target by itself | The target is listed in a group or has no underscore convention | Remove it from the group; templates are not built unless named |
| `docker build --check` prints nothing but you expected warnings | The Buildx or Dockerfile frontend version lacks the rule, or the file has a `# check=skip=` | Update Buildx, remove the skip directive |
| Warm cross-compiled build is slow | Cache not available for the builder | Keep the builder (do not remove it between runs) or export the cache |

**Debugging the lab check.** `FAIL platforms must include linux/amd64 and linux/arm64` means the bake file's platform list is missing or misspelled; `docker buildx bake --print` shows what Buildx understood. `FAIL ... imagetools does not show both platforms` means the push did not happen or went elsewhere; run `docker buildx bake --push` and then `docker buildx imagetools inspect localhost:5001/orders-api:lab`.

## 10. Best practices

- **Use a `docker-container` builder** for multi-platform and CI work, and name it so scripts can select it.
- **Publish multi-platform tags**, never per-architecture tags that people must choose between.
- **Prefer cross-compilation** where the toolchain allows; use QEMU for the rest; use native nodes when emulation is the bottleneck.
- **Describe builds in bake files** and review `docker buildx bake --print` output in pull requests.
- **Use variables for tags and registries**; never hard-code a version in several places.
- **Run `docker build --check` in CI** as an early, cheap job, and decide explicitly which rules you skip.
- **Export the cache** (`mode=max` for multi-stage builds) so CI runners do not start cold, and manage its size.
- **Pin the Dockerfile frontend** (`# syntax=docker/dockerfile:1`, or a specific version for strict reproducibility).
- **Use heredocs** for multi-line scripts and start them with `set -eu`.
- **Register QEMU emulators deliberately:** the command is privileged, so run it only on build hosts you control.
- **Treat attestations as the start of a supply-chain story** (C21), not a decoration.

## 11. Knowledge check

Answers are in `exercises/L09_answers.md`.

1. **(Multiple choice)** Which builder driver lets you create a multi-platform image and use all cache backends on a default Docker Engine install?
   a) `docker`  b) `docker-container`  c) `host`  d) `bridge`

2. **(Multiple choice)** In a Dockerfile, `TARGETARCH` is `arm64` and `BUILDARCH` is `amd64`. What does that tell you?
   a) The image will run on `amd64`, built on `arm64`  b) The image is being built for `arm64` on an `amd64` build machine  c) Both are the same platform  d) The build will fail

3. **(Conceptual)** Explain why cross-compiling the .NET build stage is usually faster than building it under QEMU for the same target.

4. **(Conceptual)** What is an image index (manifest list), and what does `docker pull orders-api:1.0` do with it?

5. **(Scenario)** A teammate runs `docker buildx build --platform linux/amd64,linux/arm64 --load -t orders-api:dev .` and gets an error. Explain and give two ways forward.

6. **(Command reading)** What does each line do?
   `docker buildx create --name lab --driver docker-container --driver-opt network=host --use`
   `docker buildx bake --print`
   `docker buildx imagetools inspect localhost:5001/orders-api:lab`

7. **(Scenario)** In a bake file, a target named `_common` sets `platforms`, and `orders-api` has `inherits = ["_common"]`. A colleague overrides the platform for one run. Write the command that builds only `orders-api` for `linux/amd64` without editing the file.

8. **(Predict the output)** What does `docker build --check` most likely report for these lines, and what is the fix for each? `FROM golang:1.23 as build` and `CMD ./server`

9. **(Practical)** Write the flag that exports a registry cache holding all stages of a multi-stage build to `localhost:5001/orders-api:buildcache`, and the flag that imports it on the next run.

## 12. Practical assignment

**Scenario.** Brewbase will run on `amd64` servers and `arm64` developer laptops. The platform team wants both APIs published as multi-platform images from one reviewed file, and the Dockerfile warnings cleaned up. Complete **C12-LAB09**.

**Requirements.**

1. `~/c12-lab09/docker-bake.hcl` defines targets `orders-api` and `inventory-api`, a `default` group that lists both, at least one variable (registry or tag), shared platforms through `inherits`, and platforms `linux/amd64` and `linux/arm64`.
2. `docker buildx bake --push` publishes both images to the local registry, and `docker buildx imagetools inspect` shows both platforms for each image.
3. `results.csv` contains **your measured** times for the emulated and the cross-compiled arm64 (or amd64, on an arm64 host) build of the .NET image, with a one-sentence explanation of the difference in a note.
4. `~/c12-lab09/lint/Dockerfile` produces no warnings from `docker build --check`.
5. `bash check.sh` prints PASS for every executed check.

Acceptance: all checks pass, or, if Docker was unavailable, the static checks pass and the report lists the Docker checks as not run. Hints: `exercises/L09_hints.md`. Reference solution: `exercises/L09_solution.md`.

## 13. Lesson summary

- BuildKit is the build engine; Buildx is the CLI plugin that exposes it; `docker build` is an alias for `docker buildx build`.
- A builder has a driver: `docker` (limited), `docker-container` (multi-platform and all cache backends), `kubernetes`, `remote`.
- A multi-platform tag is an image index that maps platforms to images; publish with `--push`; inspect with `docker buildx imagetools inspect`.
- Foreign architectures can be handled by QEMU emulation (no Dockerfile change, slow, privileged setup), cross-compilation (fast, needs toolchain support, uses `BUILDPLATFORM` and `TARGETARCH`) or native nodes (exact, needs hardware).
- Bake describes many builds in `docker-bake.hcl`: targets, groups, variables, `inherits`; `--print` reviews without building.
- Export and import the cache for CI with `--cache-to` and `--cache-from`; use `mode=max` for multi-stage builds.
- `docker build --check` lints a Dockerfile with named rules (`FromAsCasing`, `JSONArgsRecommended`, `UndefinedVar` and others).
- Heredocs and the syntax directive make Dockerfiles cleaner; provenance and SBOM attestations exist and are covered in C21.

**Next:** C12-L10 is a troubleshooting lab: diagnosing builds that fail or are slow, with six seeded faults and only CI messages to go on.

## 14. Further learning

All optional.

- **Docker: Building best practices** (Docker Inc.): includes multi-stage, caching and build-check guidance. https://docs.docker.com/build/building/best-practices/
- **Docker documentation** (Docker Inc.): the Buildx, bake, multi-platform and cache backend references. https://docs.docker.com/
- **Docker: Get started guides and workshop** (Docker Inc.): hands-on introduction, including pushing images. https://docs.docker.com/get-started/
- **DevOps Directive Docker Course** (Sid Palas): a free project-based course that covers building and registries. https://github.com/sidpalas/devops-directive-docker-course
