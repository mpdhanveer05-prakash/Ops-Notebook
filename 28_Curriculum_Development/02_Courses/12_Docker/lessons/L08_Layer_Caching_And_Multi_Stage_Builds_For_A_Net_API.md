---
id: C12-L08
course: C12
module: C12-M3
title: Layer caching and multi-stage builds for a .NET API
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C12-L07]
environment: local-containers
cost: "Free. Public images only; no accounts and no paid services."
tools: ["Docker Engine with BuildKit on Ubuntu 24.04", "Bash", "curl", ".NET SDK is NOT needed on the host (the build runs in the container)"]
diagrams: [C12-D08]
labs: [C12-LAB08]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Layer caching and multi-stage builds for a .NET API

## 1. Lesson introduction

The Brewbase `inventory-api` is written in .NET. A first attempt at containerising it is easy: start from the .NET SDK image, copy the source, run `dotnet publish`, run the result. It works. Then the team measures it. The image carries the whole SDK, the compiler, the source code and the NuGet caches, although none of that is needed to *run* the service. Every one-line code change re-downloads every package, because the restore step is below the `COPY . .`. A build that should take a few seconds takes minutes on the CI runner, and the security scanner reports hundreds of findings in tools the service never uses.

Two ideas fix almost all of this. **Layer caching** means arranging the Dockerfile so that Docker can reuse the results of steps whose inputs did not change. **Multi-stage builds** mean using one image to build and a different, much smaller image to run, copying only the finished output across. Together they give fast rebuilds and small, tidy images. BuildKit adds two more tools: **cache mounts**, which keep package caches between builds without putting them in the image, and **secret mounts**, which let a build use a credential without leaving it in any layer.

In this lesson you learn how the cache decides what to reuse, how to reorder a Dockerfile to exploit it, how to write a multi-stage Dockerfile for the .NET API on a minimal "chiseled" runtime image, how to use cache and secret mounts, and how to measure the result honestly with a cold and a warm cache.

**The problem this lesson solves:** a naive Dockerfile makes builds slow and images large and leaky. Understanding the cache and multi-stage builds lets you shorten the edit-build-test loop and ship only what the service needs.

## 2. Prerequisites

- C12-L07: you can write a Dockerfile with `FROM`, `COPY`, `RUN`, `USER` and exec-form `CMD`, and you know what the build context and `.dockerignore` are.
- A rough idea of what a .NET project file (`.csproj`) is: an XML file that lists the target framework and NuGet package references. You do not need to write C#; the lab provides a small service.
- Docker Engine with BuildKit. Without Docker you can read the lesson and run the lab's static checks.

**Self-check:**

1. Which instruction should come last in a Node.js Dockerfile: copying the source or running `npm ci`? (Copying the source, so a code change does not invalidate the install layer.)
2. Why does `USER node` come after the `npm ci`? (The install may need root, and the order keeps the later instructions and the process unprivileged; ownership is handled with `--chown`.)
3. What does `docker build --no-cache` do? (Ignores the build cache and rebuilds every step.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Predict which instruction invalidates the build cache and reorder a Dockerfile to maximise cache hits.
2. Build a multi-stage Dockerfile that compiles the Brewbase `inventory-api` with the .NET SDK and ships only the runtime.
3. Use BuildKit cache mounts and secret mounts so that package caches and credentials never land in a layer.
4. Measure build time with a cold and a warm cache and explain the difference.

## 4. Conceptual explanation

### 4.1 How the build cache decides

Each Dockerfile instruction produces a **step**. Before running a step, BuildKit computes a **cache key** and looks for a stored result with the same key. A hit means the step is skipped and the stored layer is reused (the plain output shows `CACHED`). A miss means the step runs, and its result is stored under the new key. The cache key depends on:

- **The instruction text.** Change `RUN dotnet restore` to `RUN dotnet restore --locked-mode` and the step misses.
- **The inputs of `COPY` and `ADD`.** For these, the key includes a checksum of the **content** of the files being copied (and their metadata that matters, such as mode), not their modification time. Touching a file without changing it does not invalidate the cache; changing one byte does.
- **The parent step.** Every key includes the key of the step before it. So the moment one step misses, **every later step misses as well**, because its parent changed.
- **For `RUN`, only the command text and the parent.** BuildKit cannot know what the command reads from the network. `RUN apt-get update` or `RUN curl .../latest` is cached as long as the text is unchanged, so it can serve stale results for months. Use `--no-cache` (or change the text) to force a refresh, or pin versions.
- **Build arguments that the step uses.** A different `ARG` value invalidates the steps that reference it, and, because it also changes the parent chain, every later step too.

From this follows the rule behind nearly every Dockerfile optimisation: **put the instructions whose inputs change least first, and the ones that change most last.** The base image changes rarely, the list of dependencies sometimes, and your own source code constantly.

### 4.2 Dependency-first copying

The `COPY . .` instruction is the usual cache-breaker, because it includes the files you edit all day. Anything below it is rebuilt after every code change. The fix is to split the copy:

```text
# Node.js                                   # .NET
COPY package.json package-lock.json ./       COPY InventoryApi.csproj ./
RUN npm ci --omit=dev                        RUN dotnet restore
COPY . .                                     COPY . .
```

First copy only the files that *define* the dependencies (the manifests). The install or restore step depends only on those, so it is cached until a dependency changes. Then copy the rest. A change to a source file now misses the cache only at `COPY . .` and what follows. For a .NET solution with several projects, copy each project file (and `NuGet.config`, `Directory.Packages.props` and similar files if you use them) in this first step.

Two details to check on your own projects. The restore step must see exactly the files it needs: if the project file references another project, that project file must be copied too. And the later `COPY . .` must not pull in local build output such as `bin/` and `obj/` from the laptop; ignore them in `.dockerignore`, as they may contain files for a different operating system and they change on every local build.

### 4.3 Multi-stage builds

A **multi-stage build** puts several `FROM` lines in one Dockerfile. Each `FROM` starts a new **stage** with its own filesystem. A stage can be named (`FROM ... AS build`) and a later stage can copy files out of an earlier one with `COPY --from=build /out ./`. Only the **last** stage (or the one you select with `--target`) becomes the image. Everything else, such as the compiler, the source and the caches, stays behind in stages that are never shipped.

This gives you a clean separation:

- the **build stage** uses the large SDK image because it needs the compiler and tools;
- the **final stage** uses a small runtime image and receives only the published output.

```mermaid
%% C12-D08 Multi-stage build from SDK stage to runtime image
%% Used in: C12-L08. Alt text: A flow showing the build stage on the .NET SDK image restoring packages with a cache mount, compiling and publishing to /out, and the runtime stage on a chiseled aspnet image copying only /out; the SDK, source and caches stay in the discarded build stage.
flowchart LR
    subgraph BUILD["Stage build: mcr.microsoft.com/dotnet/sdk (discarded)"]
        direction TB
        B1["COPY InventoryApi.csproj"] --> B2["RUN dotnet restore<br/>cache mount: /root/.nuget/packages"]
        B2 --> B3["COPY source"]
        B3 --> B4["RUN dotnet publish -c Release -o /out<br/>secret mount: feed_token"]
    end
    subgraph FINAL["Stage final: aspnet chiseled (shipped)"]
        direction TB
        F1["WORKDIR /app"] --> F2["COPY --from=build /out ."]
        F2 --> F3["USER APP_UID<br/>ENTRYPOINT dotnet InventoryApi.dll"]
    end
    B4 -->|"only /out crosses"| F2
    F3 --> IMG["Image: runtime and published app only"]
    B4 -.->|"SDK, source, obj, caches stay behind"| X["Not in the final image"]
    classDef ship fill:#bbf7d0,stroke:#166534,color:#1c1917
    classDef drop fill:#e5e7eb,stroke:#4b5563,color:#1c1917
    class IMG ship
    class X drop
```

*Figure C12-D08. A multi-stage .NET build: the SDK stage compiles, and only the published output crosses into the runtime stage.*

How to read it:

1. The left box is the build stage on the SDK image: project file, restore (with a cache mount), source, publish (with a secret mount available).
2. The right box is the final stage on a chiseled ASP.NET runtime image: it starts empty and receives files with `COPY --from=build`.
3. The only arrow between the boxes is the published output in `/out`; the SDK, source code and caches never cross.
4. The final stage sets a non-root user and the entrypoint, producing the shipped image.
5. The dashed arrow shows what is left behind: it exists in the build cache, but not in the image.

**Alt text:** two boxes side by side, a build stage using the SDK and a final stage using a chiseled runtime image, joined by one arrow for the published output; a dashed arrow marks the SDK, source and caches as left behind.

Other uses of stages. **`--target`** builds up to a named stage and stops: `docker build --target test .` can run unit tests in a `test` stage that the production build never includes, and `--target debug` can add debugging tools to a stage that extends the final one. BuildKit builds only the stages needed for the chosen target, so unused stages cost nothing, and independent stages can build in parallel.

### 4.4 Which .NET image for which stage

Microsoft publishes the .NET images on the Microsoft Container Registry (`mcr.microsoft.com/dotnet/...`). The four you need to tell apart:

| Image | Contains | Use it for |
|---|---|---|
| `sdk` | The .NET SDK: compiler, `dotnet` CLI, NuGet tools | The **build** stage only |
| `aspnet` | The ASP.NET Core runtime (and the base .NET runtime) | Final stage of a web API such as `inventory-api` |
| `runtime` | The .NET runtime only, no ASP.NET Core | Console apps and workers |
| `runtime-deps` | Only the native libraries a **self-contained** app needs | Apps published with the runtime inside them |

For each there are **tag variants** by operating system, for example Debian-based tags and Ubuntu-based ones. Microsoft also publishes **chiseled** Ubuntu variants (for example a tag ending in `noble-chiseled`). A chiseled image is a deliberately stripped Ubuntu: it contains only the files the runtime needs, no shell, no package manager and no other utilities, and it ships a non-root user. The result is a smaller image with fewer things to patch or exploit. Tag names change with each .NET release, so look up the current tag on the .NET Docker documentation (this course's lab uses `mcr.microsoft.com/dotnet/sdk:10.0` and `mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled`; .NET 10 is the long-term-support release at the time of writing).

Consequences of "no shell" that you must plan for:

- `RUN` instructions in the final stage cannot use `sh`. Do all file preparation in the build stage and copy the result.
- `docker exec ... sh` does not work; use the debugging methods from lesson L06.
- A `HEALTHCHECK` command cannot call `curl` or `wget`. The lab's service accepts a `--healthcheck` argument that makes the .NET process probe its own `/healthz` and exit 0 or 1, so a Compose health check can run `["CMD", "dotnet", "InventoryApi.dll", "--healthcheck"]` without a shell.

The `dotnet publish -c Release` command compiles the project in Release configuration and writes everything needed to run it (the compiled assembly, its dependency list and any package assemblies) into one output folder. In the final stage that folder is all you need alongside the runtime.

### 4.5 BuildKit cache mounts

A package restore downloads the same packages again and again. A **cache mount** gives a `RUN` step a persistent directory that lives in the **builder**, not in the image:

```dockerfile
RUN --mount=type=cache,target=/root/.nuget/packages dotnet restore
```

During this step `/root/.nuget/packages` is a directory that survives between builds, so the restore can reuse packages it has already downloaded, even when the step itself misses the layer cache (for example because a new package was added to the project file). Nothing from the mount is written into the layer, so it cannot bloat the image.

Points to remember. The cache lives on the machine that runs the builder; a fresh CI runner starts empty unless you export and import the cache (lesson L09). A step that needs files from the mount in a *later* `RUN` must mount the same cache again (the files are not in the layer). Parallel builds that share a mount can use the `sharing` option to control access. And a cache mount accelerates builds; it must never be required for correctness, because it can be empty.

### 4.6 BuildKit secret mounts, and why `ARG` and `ENV` leak

Sometimes a build really needs a credential: a token for a private NuGet or npm feed, for example. The tempting ways are `ARG TOKEN` with `--build-arg`, or `ENV TOKEN=...`, or copying a `.npmrc`. All leave the value in the image:

- `ENV` is stored in the image configuration and shows in `docker inspect`.
- `ARG` values appear in the build history; `docker history --no-trunc IMAGE` shows the commands that ran with them.
- A copied file is stored in a layer. Deleting it in a later `RUN rm` does **not** remove it from the earlier layer; anyone who pulls the image can extract that layer.

A **secret mount** avoids all of this:

```dockerfile
RUN --mount=type=secret,id=feed_token \
    if [ -s /run/secrets/feed_token ]; then echo "token available"; fi && dotnet publish ...
```

```bash
docker build --secret id=feed_token,src=./feed_token.txt .
```

The secret is mounted as a file under `/run/secrets/<id>` (or at a `target=` path you choose) **only for that `RUN` step** and is not stored in any layer or in the history. Read it inside the step, use it, and never print it. The same pattern works for an `.npmrc`: `RUN --mount=type=secret,id=npmrc,target=/root/.npmrc npm ci`. Note that a secret mount protects the *image*; the secret still exists on the build machine and in your shell history if you typed it, so keep the source file out of the repository and out of the build context (the lab's `.dockerignore` lists it).

### 4.7 Measuring builds honestly

"The build got faster" needs numbers, and the numbers need care.

- **Cold build:** nothing is cached. Use `docker build --no-cache` (it ignores the layer cache; cache mounts are a separate store, so for a truly cold run also prune the builder cache with `docker builder prune`).
- **Warm build:** run the same build again immediately with no changes. Every step should say `CACHED`.
- **Incremental build:** change one source line and build again. Only the steps from `COPY . .` onwards should run. This is the case developers feel most.
- **Measure with `time docker build --progress=plain ...`.** The plain progress shows each step, `CACHED` markers and per-step durations, so you can see *which* step costs the time. The default fancy progress hides this.
- Repeat each measurement a few times; network speed and machine load add noise. Report which machine and which Docker version you used.

Do not quote someone else's timings or sizes as if they applied to you. Image sizes depend on the exact tag, the architecture and the date; measure them with `docker image ls` and `docker image inspect -f '{{.Size}}'`. The lab records your own numbers and checks that the multi-stage image is smaller than 30 percent of the single-stage one, which is the syllabus success criterion; whether your numbers meet it depends on the tags you use, so treat the check as a measurement and not as a promise.

## 5. Architecture and working principles

### 5.1 From single-stage to multi-stage, step by step

Start with the version most people write first, kept in the lab as `Dockerfile.single`:

```dockerfile
FROM mcr.microsoft.com/dotnet/sdk:10.0
WORKDIR /src
COPY . .
RUN dotnet publish -c Release -o /app
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
ENTRYPOINT ["dotnet", "/app/InventoryApi.dll"]
```

It works, and it has four problems you can now name. The SDK, the source and the intermediate `obj` folder ship in the image (size and attack surface). `COPY . .` comes before the restore, so any edit re-runs the restore (slow). The process runs as root. And nothing keeps a credential out of the layers if one is ever added.

The multi-stage version, kept in the lab as `Dockerfile`:

```dockerfile
# syntax=docker/dockerfile:1
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
# Project file first: the restore layer is rebuilt only when dependencies change.
COPY InventoryApi.csproj ./
RUN --mount=type=cache,target=/root/.nuget/packages \
    dotnet restore
COPY . .
# The secret is visible only during this RUN and is never written to a layer.
RUN --mount=type=cache,target=/root/.nuget/packages \
    --mount=type=secret,id=feed_token \
    if [ -s /run/secrets/feed_token ]; then echo "feed token available ($(wc -c < /run/secrets/feed_token) bytes)"; fi && \
    dotnet publish -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled AS final
WORKDIR /app
COPY --from=build /out ./
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
USER $APP_UID
ENTRYPOINT ["dotnet", "InventoryApi.dll"]
```

Line by line:

- `# syntax=docker/dockerfile:1` selects the current stable Dockerfile frontend, which provides `--mount` for `RUN`. It must be the first line.
- `FROM ... sdk:10.0 AS build` starts the build stage and names it.
- `COPY InventoryApi.csproj ./` then `RUN ... dotnet restore`: the dependency layer. The cache mount keeps downloaded packages between builds.
- `COPY . .` brings in the source (and must not bring in `bin`, `obj` or the token file; `.dockerignore` excludes them).
- The `publish` step mounts the cache again and the secret, prints only the *length* of the token to show that it was present (never the value), and publishes with `--no-restore` because the restore already happened.
- `FROM ... aspnet:10.0-noble-chiseled AS final` starts the shipped stage from the minimal runtime.
- `COPY --from=build /out ./` copies only the publish output.
- `USER $APP_UID` runs as the non-root user built into the .NET images (`APP_UID` is an environment variable they define). Using the numeric ID through the variable avoids depending on a user-name lookup, and Kubernetes-style policies that require a numeric non-root user accept it.
- `ENTRYPOINT ["dotnet", "InventoryApi.dll"]` is exec form, so `dotnet` is PID 1 and receives `SIGTERM`; ASP.NET Core handles it and shuts down gracefully.

### 5.2 What the cache does on each kind of change

| What you change | Steps that run again |
|---|---|
| Nothing | None; every step prints `CACHED` |
| One line in `Program.cs` | From `COPY . .` in the build stage: the publish step. Restore stays cached; the final stage's `COPY --from=build` re-runs because its input changed |
| A package added to `InventoryApi.csproj` | From `COPY InventoryApi.csproj` on: restore (the cache mount still holds the old packages, so only new ones download), copy, publish, final copy |
| The base image tag in a `FROM` line | That stage and everything after it |
| `--no-cache` | All steps. The cache *mount* is a separate store and is not cleared by `--no-cache` |

If an incremental change re-runs the restore, the checksum of the files copied before it changed. Typical culprits: a `COPY . .` too early, an `ARG` such as a build date declared at the top, or a file such as `obj/project.assets.json` leaking in because it is not ignored.

### 5.3 Where the secret and the cache live

A cache mount is stored in the builder's own cache area, outside any image. A secret mount is a temporary in-memory-style file provided to one step; it is not part of the build cache key (changing the secret's value does not invalidate the step by itself, so a step that must re-run when the secret changes needs another trigger). Neither appears in `docker history`, `docker image inspect` or `docker save`. That property is what the lab's checks test: the dummy token must not appear in `docker history --no-trunc`, and it will not appear in an image layer unless you wrote it there.

## 6. Real-world engineering examples

All of these are illustrative scenarios, not measurements of real companies.

**Example 1: the rebuild that never hits the cache (scenario).** A team's CI shows a six-minute build for a one-line change. The Dockerfile has `COPY . .` followed by `RUN dotnet restore`. Splitting the copy so the project file is copied first and restored before the source moves the long step to a cache hit. The lesson for reviewers: look at the first `COPY` that includes source files; anything below it runs on every change.

**Example 2: the token in the history (scenario).** A developer passes `--build-arg NUGET_TOKEN=...` so the build can reach a private feed. Months later the image is pushed to a shared registry. `docker history --no-trunc` on that image prints the restore command with the token in it, because build-arg values are recorded. The token is now exposed to everyone who can pull the image and must be rotated. Replacing the build argument with `--mount=type=secret` stops new leaks; it does not repair old images.

**Example 3: the scanner noise (scenario).** A security scan of the single-stage image lists many findings in compilers and tools that the service never runs. After moving to a multi-stage build with a chiseled runtime, the scan covers only the runtime and the application, so the report is shorter and the findings are relevant. The change did not make the code safer by itself; it removed software that did not need to be there.

**Example 4: the missing shell (scenario).** After switching to a chiseled image, a health check written as `CMD curl -f http://localhost:5000/healthz` reports unhealthy forever because the image has no `curl`. The team adds a `--healthcheck` mode to the application so the check needs only the `dotnet` command that is already present. The lesson: when you remove tools, every script that used them must move with them.

## 7. Technical demonstration

Commands are for **Ubuntu 24.04 with Docker Engine and BuildKit**. Output blocks are **illustrative** (shape only; sizes and times are deliberately left out because they depend on your machine and the exact tags). What was **verified on the authoring machine** (which had the .NET 10 SDK but no Docker): the stand-in project builds and publishes with `dotnet publish -c Release`, the published app answers `/healthz` and `/stock`, `POST /reservations` for more stock than exists returns HTTP 409, and `dotnet InventoryApi.dll --healthcheck` exits 0 when the service is up and 1 when it is not. The Docker commands below were **not** run.

### 7.1 What `dotnet publish` produces

Run in the project folder with the SDK installed (on the authoring machine, on Windows):

```text
InventoryApi.deps.json
InventoryApi.dll
InventoryApi.exe
InventoryApi.pdb
InventoryApi.runtimeconfig.json
InventoryApi.staticwebassets.endpoints.json
web.config
```

That small folder is all the runtime stage needs. On Linux the native launcher is called `InventoryApi` with no `.exe`, and the Dockerfile starts the app with `dotnet InventoryApi.dll` anyway. The `.pdb` file holds debug symbols.

### 7.2 Single-stage versus multi-stage, measured

```bash
cd ~/c12-lab08/inventory-api
docker build -q -t inv:single -f Dockerfile.single .
docker build -q -t inv:multi  -f Dockerfile --secret id=feed_token,src=feed_token.txt .
docker image ls --format 'table {{.Repository}}:{{.Tag}}\t{{.Size}}' | grep '^inv:'
```

```text
inv:multi     <size>
inv:single    <size>
```

`<size>` stands for the values on your machine. Compute the ratio with `docker image inspect -f '{{.Size}}'` for both. The lab does this and also lists what is in each image so you can see *why* the difference exists: `docker run --rm --entrypoint ls inv:single /src` works (the source is there), while `docker run --rm --entrypoint ls inv:multi` fails because the chiseled image has no `ls`.

### 7.3 Cold, warm and incremental builds

```bash
docker builder prune -af                      # empty the build cache (also the cache mounts)
time docker build --progress=plain -f Dockerfile --secret id=feed_token,src=feed_token.txt . 2>&1 | tail -n 15   # cold
time docker build --progress=plain -f Dockerfile --secret id=feed_token,src=feed_token.txt . 2>&1 | tail -n 15   # warm
```

Warm output, illustrative:

```text
#6 [build 2/6] WORKDIR /src
#6 CACHED
#7 [build 3/6] COPY InventoryApi.csproj ./
#7 CACHED
#8 [build 4/6] RUN --mount=type=cache,target=/root/.nuget/packages dotnet restore
#8 CACHED
...
```

Every step shows `CACHED`. Now change one line in `Program.cs` (for example the starting stock of `oat-milk`) and build again:

```text
#7 [build 3/6] COPY InventoryApi.csproj ./
#7 CACHED
#8 [build 4/6] RUN ... dotnet restore
#8 CACHED
#9 [build 5/6] COPY . .
#10 [build 6/6] RUN ... dotnet publish ...
```

The restore stays cached; only the source copy and the publish run. Record the three durations in a small table and explain the order of magnitude differences in your own words. If your warm build is *not* much faster, look for the first non-`CACHED` step.

### 7.4 Proving a secret does not leak

First make the mistake on purpose in a scratch Dockerfile:

```dockerfile
FROM alpine:3.20
ARG TOKEN
RUN echo "using token $TOKEN" > /dev/null
```

```bash
docker build -q -t leak-demo --build-arg TOKEN=not-a-real-token-1234 -f leak.Dockerfile .
docker history --no-trunc leak-demo | grep -c not-a-real-token-1234
```

```text
1
```

The non-zero count shows the value is stored in the history (the exact output format depends on the Docker version; if the count is 0 on your version, inspect `docker history --no-trunc leak-demo` yourself). Now check the real multi-stage image from the lab:

```bash
docker history --no-trunc inv:multi | grep -c "$(tr -d '\n' < feed_token.txt)"
```

```text
0
```

Zero matches: the secret mount left no trace. Clean up with `docker rmi leak-demo inv:single inv:multi`.

## 8. Hands-on lab

**C12-LAB08: Containerise the Brewbase inventory API with a multi-stage build** (tier: local-containers, free, about 75 to 105 minutes including builds). Full instructions: `labs/LAB08_Containerise_The_Brewbase_Inventory_API/README.md`.

Summary: you receive a small .NET minimal API that stands in for `inventory-api`, with a dummy "feed token" file. You build it first as a single-stage SDK image and then as a multi-stage image on a chiseled runtime base, using a cache mount and a secret mount. You record image sizes and cold and warm build times for both in `results.csv`, prove with `docker history` that the token is absent, and check that the multi-stage image is under 30 percent of the single-stage size.

Quick start (Bash on Linux with Docker Engine):

```bash
cd labs/LAB08_Containerise_The_Brewbase_Inventory_API
bash setup.sh        # creates ~/c12-lab08 with inventory-api, feed_token.txt and a results.csv template
# write Dockerfile.single, Dockerfile and .dockerignore in ~/c12-lab08/inventory-api; fill ~/c12-lab08/results.csv
bash check.sh        # PASS/FAIL/SKIP lines; exits non-zero if anything fails
```

`solution.sh` writes the reference Dockerfiles and, if Docker is available, measures and fills `results.csv` for you; use it after your own attempt. `cleanup.sh` removes the images, container and folder. Without Docker, `check.sh` runs the static checks and the `results.csv` structure checks only, and `solution.sh` writes clearly marked **illustrative placeholder** numbers (not measurements) so that the structure checks can pass.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Every build re-runs `dotnet restore` | `COPY . .` before the restore, or a changing `ARG` near the top | Copy the project file first, restore, then copy the source; declare changing `ARG`s late |
| The final image is almost as big as the SDK image | The last `FROM` is still the SDK image, or the stages were not separated | The final stage must use `aspnet` (or `runtime`), and copy from the build stage with `--from` |
| `COPY --from=build` says the path is not found | Wrong stage name, or the publish output directory differs | Check `AS build` spelling and `-o /out` |
| `unknown flag: --mount` | Old builder, or missing syntax directive in an old Engine | Use a current Docker Engine with BuildKit; add `# syntax=docker/dockerfile:1` as the first line |
| `failed to read secret ... not found` or an empty secret | `--secret id=feed_token,src=...` missing at build time, or wrong id | The `id` in the Dockerfile and on the command line must match |
| The container exits immediately with a `sh` error | The chiseled image has no shell, but a `RUN`, `CMD` or health check uses `sh` | Use exec form, do preparation in the build stage, use a `--healthcheck` style command |
| `Permission denied` writing in the final image | Non-root user and root-owned directory | Set ownership in the build stage (`COPY --chown`) or write to a mounted volume |
| The warm build is not faster than the cold one | A step is not `CACHED`: its inputs changed | Read the `--progress=plain` output and find the first step without `CACHED` |
| Restore re-downloads everything on CI | The cache mount lives on the builder, and the runner is new | Export and import the cache (lesson L09) or use a persistent builder |
| The token shows up in `docker history` | It was passed as `ARG` or `ENV` | Use `--mount=type=secret`; rotate the token |

**Debugging the lab check.** `FAIL multi-stage image is not under 30% of the single-stage size` means one of the images is not what you think. Run `docker image ls` and `docker history inv:multi` and confirm that the final stage is the chiseled `aspnet` image and that `COPY --from=build` is the only large layer. `FAIL results.csv: ... is empty` means a measurement is missing; the check never invents numbers.

## 10. Best practices

- **Order by volatility:** base image, tooling, dependency manifests, install or restore, source, build.
- **Copy manifests first** and run the restore or install before copying the source.
- **Use multi-stage builds** so the shipped image contains the runtime and the application only.
- **Choose the smallest runtime image that still suits you** (chiseled, distroless) and plan for having no shell: do preparation in the build stage and use exec-form commands.
- **Use cache mounts** for package caches, and never rely on them for correctness.
- **Use secret mounts** for credentials at build time; never `ARG`, `ENV` or `COPY` a secret; rotate any secret that has been in an image.
- **Keep `bin`, `obj`, `.git` and token files out of the context** with `.dockerignore`.
- **Run as non-root** in the final stage (`USER $APP_UID` in the .NET images).
- **Measure cold, warm and incremental builds** with `--progress=plain`, and record the machine and versions.
- **Pin tags** (at least the major version, ideally the digest) and update them on purpose.
- **Use `--target`** for test and debug stages so production images stay clean.

## 11. Knowledge check

Answers are in `exercises/L08_answers.md`.

1. **(Multiple choice)** A Dockerfile has `COPY . .` followed by `RUN dotnet restore`. You change one line of C# code. What happens to the restore step?
   a) It stays cached because the project file did not change  b) It runs again because `COPY . .` produced a new layer and every later step misses  c) It runs only if the build is cold  d) It is skipped by `--no-restore`

2. **(Multiple choice)** In a multi-stage build, which statement is true?
   a) Every stage becomes part of the final image  b) Only the last stage (or the `--target` stage) is the image; files from earlier stages must be copied explicitly  c) Stages must use the same base image  d) `COPY --from` can only copy from the immediately preceding stage

3. **(Conceptual)** Why can `RUN apt-get update && apt-get install -y something` be served from the cache long after packages have changed, and how do you handle it?

4. **(Conceptual)** Explain why putting a build token in `ARG` is unsafe even though `ARG` values are not available in the running container.

5. **(Scenario)** The multi-stage Dockerfile builds, but the container is `unhealthy` forever. The `HEALTHCHECK` is `CMD curl -f http://localhost:5000/healthz`. The final image is `aspnet:10.0-noble-chiseled`. Explain and fix.

6. **(Predict the output)** A warm rebuild is run after changing only a comment in `Program.cs`. Which of these steps print `CACHED`: base image pull, `COPY InventoryApi.csproj ./`, `RUN dotnet restore`, `COPY . .`, `RUN dotnet publish`? Explain.

7. **(Calculation)** The single-stage image is 1,000 MB and the multi-stage image is 280 MB. Does it meet the "under 30 percent" criterion? (These numbers are an exercise, not measurements.) What would the maximum size be?

8. **(Scenario)** CI runners are created fresh for each job and the restore always downloads every package, although the Dockerfile uses a cache mount. Explain why and name one way to improve it.

9. **(Practical)** Write the `docker build` command that builds the `test` stage only, passing a secret with id `feed_token` from the file `./feed_token.txt`, and tags the result `inv:test`.

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants `inventory-api` shipped as a small, fast-building, non-root image, and wants evidence that the build does not leak the private feed token. Complete **C12-LAB08** and add a short results table to your hand-in.

**Requirements.**

1. `Dockerfile.single` builds a single-stage SDK image; `Dockerfile` builds a multi-stage image whose final stage is a chiseled `aspnet` runtime image.
2. In `Dockerfile` the project file is copied and restored **before** the source is copied, a NuGet cache mount is used, and the token is supplied only through a secret mount (no `ARG` or `ENV` for it).
3. The final image runs as a non-root user and answers `/healthz` on port 5000 when run.
4. `results.csv` contains your **own measured** sizes and cold and warm build times for both images, and the multi-stage size is under 30 percent of the single-stage size.
5. `docker history --no-trunc` for the multi-stage image contains no trace of the token value.
6. A short note (five sentences or fewer) explains the difference between cold and warm times for the multi-stage image, referring to the `CACHED` lines you saw.

Acceptance: `bash check.sh` passes all executed checks. If Docker is unavailable, run the Docker checks by hand later and say in your note that they were not verified. Hints: `exercises/L08_hints.md`. Reference solution: `exercises/L08_solution.md`.

## 13. Lesson summary

- BuildKit's cache key for a step depends on the instruction text, the content checksums of copied files, the parent step and the build arguments it uses. One miss invalidates every later step.
- `RUN` is cached by command text only, so commands that read the network can be stale; use `--no-cache` or pin versions.
- Copy dependency manifests first, restore or install, then copy the source.
- A multi-stage build compiles in an SDK stage and ships only the output in a runtime stage; `COPY --from=NAME` crosses the boundary; `--target` stops at a stage.
- .NET images: `sdk` for building, `aspnet` for web APIs, `runtime` for console apps, `runtime-deps` for self-contained apps; chiseled variants have no shell or package manager and a non-root user.
- A cache mount keeps package caches in the builder, outside the image; a secret mount provides a credential to one step and leaves no trace in layers or history.
- `ARG`, `ENV` and copied files leak secrets into the image or its history; deleting a file in a later layer does not remove it.
- Measure cold, warm and incremental builds with `--progress=plain` and report your own numbers.

**Next:** C12-L09 goes deeper into BuildKit and Buildx: multi-platform builds, bake files, cache export for CI and Dockerfile build checks.

## 14. Further learning

All optional.

- **Docker: Building best practices** (Docker Inc.): the official guide to multi-stage builds, cache use and secrets. https://docs.docker.com/build/building/best-practices/
- **Docker documentation** (Docker Inc.): the BuildKit, cache mount and secret mount references. https://docs.docker.com/
- **Distroless container images** (Google, GoogleContainerTools): another family of minimal runtime images, with a similar no-shell trade-off. https://github.com/GoogleContainerTools/distroless
- **dive** (Alex Goodman, open source): a tool for exploring image layers and wasted space. https://github.com/wagoodman/dive
