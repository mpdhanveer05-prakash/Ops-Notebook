---
id: C12-L17
course: C12
module: C12-M6
title: Image optimisation, measured
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C12-L10, C12-L16]
environment: local-containers
cost: "Free. Public base images only; no accounts."
tools: ["Docker Engine 26 or newer with Buildx", "dive (optional but recommended)", "Trivy (optional, for CVE counts)", "hyperfine (optional)", "curl, Python 3", "Ubuntu 24.04 (VM, WSL2 or native)"]
diagrams: []
labs: [C12-LAB17]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Image optimisation, measured

## 1. Lesson introduction

A teammate proudly reports that she "optimised" the Brewbase `orders-api` image by switching the base image to Alpine. The image is smaller. Two days later the service crashes on a staging machine with `Error: ... not found` for a native module that ships a binary compiled for glibc, and nobody can open a shell in the container to look, because the new image has no shell habits the team knows. The size went down, the pull time went down, and the time to diagnose went up by an afternoon.

Another teammate says the opposite: "image size does not matter, storage is cheap". Then the deploy to a branch office on a slow link takes eleven minutes where it should take one, and the vulnerability scanner reports hundreds of findings in packages the service never calls.

Both are arguing from feelings. This lesson replaces feelings with a method. You will learn what actually makes an image large, which base image families exist and what each costs you, how to remove bulk safely, and, above all, **how to measure** size, layers, vulnerability count, pull time, build time and start time before and after a change, so that you can write down a trade-off and defend it.

**The problem this lesson solves:** "smaller" is not the same as "better". An image should be only as small as it can be while remaining debuggable, compatible and familiar to the team, and the claim that a change helped is only worth something if it is backed by a before-and-after measurement.

## 2. Prerequisites

- [C12-L10](L10_Diagnosing_Failed_And_Slow_Builds.md): how build cache and layers behave, and how to read `docker build --progress=plain`.
- [C12-L16](L16_Registries_Tagging_Strategy_And_Pull_Limits.md): what a registry stores and why pull time depends on compressed layers.
- A working Dockerfile for a Node.js service (C12-L07) and a multi-stage build for a .NET service (C12-L08).

**Self-check:**

1. If a Dockerfile adds a 100 MB file in one instruction and deletes it in the next, how big is the final image, roughly? (About 100 MB larger than without the file: layers only add; the delete hides the file but the earlier layer still holds it.)
2. What does `docker image ls` show in the SIZE column? (The uncompressed size of the image's content on local disk.)
3. What does a multi-stage build let you leave behind? (The build tools and intermediate files of earlier stages; only what is copied into the final stage ships.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare base image families (Debian slim, Alpine/musl, distroless, chiseled, scratch) on size, CVE count, debuggability and compatibility.
2. Reduce image size and layer count of a service and quantify the result with dive and `docker image ls`.
3. Measure pull time, build time and container start time before and after optimisation and report the trade-offs.

## 4. Conceptual explanation

### 4.1 What makes an image big

An image is the sum of its layers, and layers only ever add. Four sources account for almost all the bulk:

1. **The base image.** A full distribution image carries a package manager, a shell, common utilities, locale and documentation files, and sometimes compilers. For a small service the base is the biggest single part by a wide margin.
2. **Build tools left in the runtime image.** A compiler, the .NET SDK, `git`, `npm` with a download cache, header files: needed to build, useless to run.
3. **Caches and leftovers from installing.** The package index downloaded by `apt-get update`, the `npm` cache, `pip` wheels, build intermediates. These are legitimate during a build and dead weight afterwards.
4. **The application itself, with more than it needs.** Development dependencies, test files, documentation, source maps, the `.git` folder, a copied `node_modules` from your laptop.

A fifth, subtler source is **duplicated bytes across layers**: change a file's permissions with `chmod` or `chown` in a later `RUN`, and that layer stores a full copy of the file again. Copying with `COPY --chown=...` or `COPY --chmod=...` avoids the second copy.

Because deleting in a later layer does not give the space back, the fix is always to **not put the bulk in a layer in the first place**: choose a smaller base, build in an earlier stage and copy only the result, and clean up in the same instruction that created the mess.

### 4.2 Base image families

The base image decides most of your size, most of your CVE count and most of your debugging experience. The families, from largest to smallest:

| Family | What is in it | Strengths | Costs |
|---|---|---|---|
| **Full distribution** (`node:22`, `ubuntu`, `debian`) | A complete userland: shell, package manager, compilers in the "build-deps" variants | Everything works; every tutorial applies; easy to debug | Largest; most packages to scan and patch |
| **Slim** (`node:22-slim`, `python:3.13-slim`) | Debian with documentation, extra tools and compilers removed, glibc kept | Small saving without surprises; still has a shell and `apt` | Not the smallest; missing some tools native modules may need to compile |
| **Alpine** (`node:22-alpine`) | A tiny Linux using **musl** libc and **BusyBox** tools | Very small; fewer packages | musl is not glibc: prebuilt binaries for glibc fail; DNS and locale behaviour differ in details; BusyBox tools have different flags |
| **Distroless** (Google, e.g. `gcr.io/distroless/nodejs22-debian12`) | Only the language runtime, its libraries, CA certificates, timezone data and a non-root user: no shell, no package manager | Small; very few packages to scan; harder to abuse | No shell to `exec` into: debugging needs another approach (4.3) |
| **Chiseled** (Ubuntu chiseled images; for .NET, `...-noble-chiseled` tags) | Ubuntu packages cut down to the files actually needed ("slices"), non-root user, no shell | Small, glibc-based, from a familiar distribution | No shell or package manager; availability depends on the runtime |
| **scratch** | Nothing at all | The smallest possible | Only for fully static binaries (typically Go, or Rust with a static target); no CA certificates, no timezone data, no `/etc/passwd` unless you copy them in |

Check the exact tags on the vendor's page when you build: variant names change between releases (for example the distribution release inside the tag, such as `bookworm` or `noble`).

**Alpine and musl in more detail**, because it is the most common source of surprises. glibc and musl are two implementations of the C standard library. A program compiled against glibc cannot, in general, run on a musl system. For Node.js this matters when a dependency downloads a **prebuilt native binary**: if the maintainers publish one only for glibc, `npm install` on Alpine either falls back to compiling from source (which needs a compiler and slows the build) or fails at run time. For .NET it matters for the runtime variant you choose (`-alpine` images exist, and use the `InvariantGlobalization` setting or extra ICU packages to handle culture data). Alpine is a fine choice when you have **tested** your dependencies on it; it is a poor choice when chosen only for the number in the SIZE column.

### 4.3 The cost you do not see in the size column: debuggability

A minimal image removes your tools along with the bulk: no `ps`, no `curl`, often no shell. That is good for security (an attacker who gets in finds nothing to use) and bad for the person on call. The accepted techniques are:

- **An ephemeral debug container** that shares the target's namespaces: `docker run --rm -it --pid=container:orders --network=container:orders nicolaka/netshoot` gives you a full toolbox looking at the same processes and network without changing the image (`docker debug` is a Docker Desktop and subscription feature; the `--pid` and `--network` options work on any engine).
- **A `:debug` image variant** for distroless, which adds a BusyBox shell, used in a test environment, never shipped.
- **Good logs, a health endpoint and metrics** that make a shell unnecessary in the first place (the 12-factor idea from the first lesson).

Decide this **before** adopting a minimal base. A team that cannot debug a stripped image will end up reverting to a bigger one under pressure.

### 4.4 Reducing bulk in the build

The techniques below are ordered by how much they usually give you for the least risk.

**1. Multi-stage builds.** Build in a fat stage (compiler, SDK, dev dependencies), copy only the artefact into a small final stage. You met this for .NET; the Node.js equivalent is installing all dependencies in one stage and copying only the pruned result.

**2. Install only runtime dependencies.** For Node: `npm ci --omit=dev` (or `npm prune --omit=dev` after a build step), with `NODE_ENV=production`. For Python: `pip install --no-cache-dir`. For .NET: publish with `dotnet publish -c Release -o /out`, and consider `-p:PublishTrimmed=true` for self-contained deployments. Trimming removes unreferenced code but can break code that uses reflection; ASP.NET Core support for trimming is limited, so measure and test before adopting it.

**3. Clean up in the same layer.** The pattern for Debian-based images is one `RUN` that updates, installs without recommended packages and removes the package lists:

```dockerfile
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
```

Because the three commands run in **one** layer, the lists never persist. Split them into three `RUN` instructions and the lists stay in the first layer forever. A BuildKit **cache mount** (`RUN --mount=type=cache,target=/var/cache/apt ...`) is the modern alternative: the cache is kept between builds on the builder, but is never part of any layer.

**4. Copy only what you need.** `COPY package.json server.js ./` instead of `COPY . .`, plus a `.dockerignore` that excludes `.git`, `node_modules`, tests, documentation and local environment files. This helps size, build cache and secrets hygiene at the same time.

**5. Avoid duplicate layers from ownership changes.** Use `COPY --chown=10001:10001`, not a `chown -R` afterwards.

**6. Fewer layers is a side effect, not a goal.** Combining `RUN` steps reduces layer count and sometimes size, but cache efficiency goes down when unrelated steps are merged: a change to the last step rebuilds everything in the merged layer. Merge steps that belong together (install and clean), not everything.

### 4.5 What to measure, and how

An optimisation claim needs a before number and an after number, measured the same way. There are six measurements; each answers a different question.

| Measurement | Question it answers | Tool | Pitfall |
|---|---|---|---|
| **Local (uncompressed) size** | How much disk does this image use on a host? | `docker image ls`, `docker image inspect -f '{{.Size}}'` | Shared layers are counted in each image that uses them, so the sum over several images overstates real disk use; `docker system df -v` counts shared layers once |
| **Compressed (registry) size** | How many bytes cross the network on a pull? | `docker manifest inspect IMAGE` (sums the layer sizes) after a push, or the registry's own UI | Differs a lot from local size: text compresses well, already-compressed files do not |
| **Layer count and per-layer size** | Where did the bytes come from? | `docker history IMAGE`, `dive IMAGE` | Layer count alone says little; look at sizes |
| **Wasted bytes and efficiency** | How much is duplicated or deleted-but-still-stored? | `dive` (efficiency score, wasted space); `CI=true dive IMAGE` prints a summary and can fail a build below a threshold | A score of 100 percent does not mean the image is small |
| **Vulnerability count** | How many known flaws does the scanner report? | `trivy image IMAGE` (counts by severity) | The count depends on the scanner database date; compare two images **scanned on the same day with the same tool** |
| **Time: pull, build, start** | How long does a deployment take, a rebuild take, a restart take? | `time docker pull` from a cold cache; `time docker build` with and without cache; `hyperfine` or a loop for start time | Network noise: repeat three times and report the median; say what "cold" means |

**Size, compressed versus uncompressed.** Two numbers are always involved and people mix them up. The uncompressed size is what the Docker daemon stores in its local storage; it determines disk use and extraction time. The compressed size is what the registry stores and what a pull downloads; it determines network time. A change can improve one more than the other, and the report should say which one it quotes.

**Cold and warm pulls.** A pull measurement is only meaningful from a **cold cache**: remove the image (and any image that shares its layers) first. A warm pull transfers nothing and measures nothing.

**Start time.** For a service, the useful figure is "time from `docker run` until the health endpoint answers", not the time until the container exists. In Bash this is a loop that polls `curl` and subtracts two timestamps; the lab provides it. For quick comparisons of the container machinery itself, `hyperfine --warmup 1 'docker run --rm IMAGE true'` runs a command many times and reports mean and spread. Start time usually differs far less between base images than size does; if it does not, the process itself dominates.

**Build time.** Measure both a **clean build** (`docker build --no-cache`) and a **rebuild after a one-line source change**. Optimising a base image can speed up the first and do nothing for the second; for developer experience the second matters more, and it depends on layer order (C12-L10), not on size.

**Report numbers honestly.** State the machine, the date, the tool versions, whether the cache was cold, and the number of repetitions. A single run on a laptop with other programs running is an indication, not a result.

### 4.6 When not to optimise

Stop when the next step costs more than it saves. Reasons to keep a bigger image:

- **Debuggability.** If the on-call team cannot get a shell or tools into the container, the next incident is longer.
- **Compatibility.** Native modules, a glibc-only vendor library, `locale` or time-zone needs. A working image is smaller than a crashing one.
- **Familiarity.** An image the team understands and patches regularly is safer than an exotic one nobody owns.
- **Rarity of the benefit.** A service deployed twice a month to a data-centre registry on the same network gains little from a 100 MB saving; the same saving matters a lot for an image pulled by hundreds of nodes after every release, or over a slow link.
- **Security gain is not proportional to size.** Fewer packages usually means fewer findings, but a small image with an old runtime can be worse than a larger, patched one. Count what matters (fixable high and critical findings) and keep the base updated.

## 5. Architecture and working principles

### 5.1 The measurement loop

The method has five steps, and the order is the point.

1. **Baseline.** Build the current image and record all six measurements with the exact commands. Keep the Dockerfile and the numbers in version control.
2. **One change at a time.** Change the base image, or the build, not both. If three things change and the image shrinks, you do not know which one mattered.
3. **Rebuild and re-measure** with the same commands on the same machine.
4. **Verify behaviour.** A smaller image that no longer starts is not an optimisation. Run the health check, run the tests, run a request through the service.
5. **Decide and write down the trade-off:** what you gained, what you gave up, and what you rejected and why.

### 5.2 Where the bytes go: a worked reading of `docker history`

`docker history IMAGE` lists the layers from newest to oldest with the instruction that created each and its size. To read it, scan the SIZE column for the few large rows and then read the instruction in that row. In a typical full-base Node image, one row is the base's own layers (several rows with large sizes and `<missing>` as the image ID, which only means the layer came from another image), one row is `COPY . .` and a small row is the `CMD`. If the `COPY . .` row is larger than your source code should be, something big was copied (a `node_modules`, a `.git`, a data folder): the cure is a `.dockerignore`, not a smaller base.

`dive IMAGE` shows the same information layer by layer with the files added, changed and removed in each, plus the **efficiency** score (the share of bytes that is not wasted by duplicates or by files deleted in later layers) and the **wasted bytes**. Use it to find the layer that produced a surprise; use `docker image ls` for the headline size.

### 5.3 Illustrative arithmetic for a results table

The arithmetic below uses **invented numbers to show the calculation. They are illustrative, not measurements**; your table will contain your own measured values.

| Variant | Size (MB) | Layers | Reduction against baseline |
|---|---|---|---|
| baseline | 1000 | 8 | 0 percent |
| slim | 250 | 6 | (1000 - 250) / 1000 = 75 percent |
| alpine | 150 | 6 | (1000 - 150) / 1000 = 85 percent |
| distroless | 190 | 5 | (1000 - 190) / 1000 = 81 percent |

Reduction is `(baseline - variant) / baseline`. Notice that the order by size does not decide the recommendation: if alpine failed the compatibility test or the debugging test, it would not be the answer, however small. A results table is an input to a decision, not the decision.

## 6. Real-world engineering examples

**Example 1: the base image that was already the problem.** A team's Node image is far larger than the application. `docker history` shows a large base and a `COPY . .` that included the developer's local `node_modules`, doubling the dependency tree and baking in binaries built for the wrong platform. A `.dockerignore` and `npm ci --omit=dev` in a multi-stage build removed most of the difference before anyone changed the base image.

**Example 2: Alpine and the native module.** A service uses an image-processing library that ships a prebuilt glibc binary. On Alpine the install compiles it from source, the build takes much longer and the image needs a compiler, which was then left in the final image. Switching to a slim Debian base kept the build simple and the image small enough, and the team wrote down why.

**Example 3: the distroless incident.** A team adopts distroless for all services. The first incident involves a DNS failure inside a container, and nobody can run `nslookup`. The team adds a documented ephemeral-debug procedure with a `netshoot` container that shares the target's network namespace, and rehearses it. The next incident is fixed in minutes.

**Example 4: the release that pulled slowly.** A regional deployment pulls one new image to 200 nodes behind a constrained link. Compressed size, not local size, sets the time. Splitting the dependency layer from the application layer means each release transfers only the small application layer, because the dependency layer is unchanged and already present on the nodes. Layer order saved more than base-image choice.

*These are illustrative scenarios, not reports about named organisations.*

## 7. Technical demonstration

These commands run on **Ubuntu 24.04 with Docker Engine**. The service is the dependency-free stand-in for `orders-api` used in the lab. The commands and the shape of the output are shown; the numbers are placeholders, because sizes and times depend on your machine, network and the date of the image builds.

### 7.1 Baseline

```dockerfile
# Dockerfile.baseline
FROM node:22
WORKDIR /app
COPY . .
EXPOSE 3000
CMD ["node", "server.js"]
```

```bash
docker build -f Dockerfile.baseline -t orders:baseline app/
docker image ls orders:baseline
docker history orders:baseline | head
```

```text
REPOSITORY   TAG        IMAGE ID       CREATED          SIZE
orders       baseline   <id>           a few seconds    <size>
```

Note the SIZE and the number of layers (`docker image inspect -f '{{len .RootFS.Layers}}' orders:baseline`). The `COPY . .` instruction copies everything in the build folder, including the `docs/` folder. That is the first thing to fix, whatever base you use.

### 7.2 Three alternatives, one change each

```dockerfile
# Dockerfile.slim
FROM node:22-slim
WORKDIR /app
COPY package.json server.js ./
USER node
EXPOSE 3000
CMD ["node", "server.js"]
```

`USER node` uses the non-root user that the official Node images provide. For the Alpine variant only the first line changes (`FROM node:22-alpine`). The distroless variant has no shell and no `node` user name, but the `:nonroot` tag selects a non-root user, and the image's entrypoint is already the Node binary, so `CMD` is only the script:

```dockerfile
# Dockerfile.distroless
FROM gcr.io/distroless/nodejs22-debian12:nonroot
WORKDIR /app
COPY package.json server.js ./
EXPOSE 3000
CMD ["server.js"]
```

Build all three and compare:

```bash
for v in slim alpine distroless; do docker build -f Dockerfile.$v -t orders:$v app/; done
docker image ls orders --format 'table {{.Tag}}\t{{.Size}}'
```

```text
TAG          SIZE
baseline     <size>
slim         <size>
alpine       <size>
distroless   <size>
```

If the distroless pull fails with `manifest unknown`, the tag for your Node major version differs; list the available tags on the project's page (the lab lets you override the image).

### 7.3 Look inside with dive

```bash
dive orders:slim
CI=true dive orders:slim
```

The first command opens an interactive view: arrow keys move between layers and the right panel shows the file tree of each. The second prints a summary for scripts:

```text
  efficiency: <percent> %
  wasted bytes: <bytes>
  userWastedPercent: <percent> %
Result:PASS [Total:3] [Passed:3] [Failed:0] [Warn:0] [Skipped:0]
```

(The exact lines depend on the dive version and the `.dive-ci` rules in the folder.) A stand-in image of a few files has an efficiency near 100 percent; the interesting use is on larger images.

### 7.4 Compressed size, cold pull, start time

```bash
# Compressed size of the layers needs the image in a registry; use the local registry from L16:
docker tag orders:slim localhost:5443/orders:slim && docker push localhost:5443/orders:slim
docker manifest inspect localhost:5443/orders:slim | python3 -c 'import json,sys; d=json.load(sys.stdin); print(sum(l["size"] for l in d["layers"]))'

# Cold pull of the base image: remove, then time the pull, three times
for i in 1 2 3; do docker image rm -f node:22-slim >/dev/null 2>&1; /usr/bin/time -f '%e s' docker pull -q node:22-slim >/dev/null; done

# Start time: from run until /healthz answers
bash measure.sh slim node:22-slim
```

`docker manifest inspect` against a TLS registry with a private CA needs the CA trusted by the daemon (L16); for a quick demonstration use the Docker Hub copy of your image or skip this step. `/usr/bin/time -f '%e s'` prints elapsed wall-clock seconds. The lab's `measure.sh` automates every measurement and writes a CSV row; the rows look like:

```text
variant,base_image,size_bytes,layers,cve_critical,cve_high,pull_ms,start_ms,health
slim,node:22-slim,<bytes>,<n>,<n or n/a>,<n or n/a>,<ms>,<ms>,ok
```

### 7.5 Vulnerability counts

```bash
trivy image --severity CRITICAL,HIGH --quiet orders:baseline
trivy image --severity CRITICAL,HIGH --quiet orders:slim
```

Trivy prints a table per target (the operating system packages and, if present, the language packages) with the package, the vulnerability ID, the severity, the installed and fixed versions. Count the rows, or use `--format json`. Run both scans **on the same day with the same Trivy version** and record both; the database changes daily. Trivy itself is covered in the next lesson.

**Common errors.** `docker: Error response from daemon: ... manifest unknown` for a distroless tag means the tag does not exist; check the project page. `exec /usr/local/bin/docker-entrypoint.sh: no such file or directory` is the classic musl/glibc mismatch (a glibc binary on Alpine) or a script with Windows line endings. `Error: Cannot find module '/app/server.js'` after switching to a `COPY` of named files means a file you need was not listed. A start time that reads `-1` means the container never answered `/healthz` within the time limit: read `docker logs` for the container.

## 8. Hands-on lab

**C12-LAB17: Shrink orders-api and inventory-api and prove it** (tier: local-containers, free, about 90 to 120 minutes). Full instructions: `labs/LAB17_Shrink_The_Brewbase_Images_And_Prove_It/README.md`.

Summary: starting from a baseline `FROM node:22` image of the Brewbase `orders-api` stand-in, you write three variants (slim, Alpine, distroless), and `measure.sh` records size, layer count, Trivy CVE counts (if Trivy is installed), cold pull time of the base image, start time until `/healthz` answers, and the health result for each, into `results.csv`. You then write a recommendation. The `.NET` `inventory-api` is a manual stretch goal with a chiseled runtime image. `check.sh` verifies that every recorded size matches the real image, every health check passed, at least one variant is 50 percent or more smaller than the baseline, and the report exists.

Quick start (Bash on Linux with Docker):

```bash
cd labs/LAB17_Shrink_The_Brewbase_Images_And_Prove_It
bash setup.sh                                   # creates ~/c12-lab17
bash ~/c12-lab17/measure.sh baseline node:22    # measure the starting point
# write ~/c12-lab17/dockerfiles/Dockerfile.slim etc., then measure each
bash check.sh
```

`bash solution.sh` writes and measures the reference variants; `bash cleanup.sh` removes the images and the folder. **Status:** scripts are syntax-checked only; they have not been run against a container engine. Any numbers you obtain are yours to record; the lab ships none.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The image did not shrink after deleting files in a later `RUN` | Layers only add; the earlier layer still holds the files | Do not create the files in a layer; use multi-stage or clean up in the same `RUN` |
| `apt-get install` fails with "Unable to locate package" in a later step | `apt-get update` was in an earlier layer and was cached or cleaned | Put `update`, `install` and cleanup in one `RUN` |
| Alpine image crashes with `not found` or `Error loading shared library` | A glibc-compiled binary on musl | Use a slim Debian base, or a package built for musl, and test dependencies |
| Container exits at once on distroless | Wrong `CMD` form (the entrypoint is already `node`), or a shell script as the command | Use `CMD ["server.js"]`; there is no shell for script wrappers |
| Cannot `docker exec ... sh` into a minimal image | There is no shell | Use an ephemeral debug container sharing the namespaces, or a `:debug` variant in test |
| CVE counts differ between two scans of the same image | The vulnerability database updated | Scan both images the same day with the same version, and record both |
| Pull time looks the same before and after | The image was already cached, or layers are shared | Remove the image and the base before timing; repeat three times |
| Image is small but the rebuild is slow | Layer order puts the changing source before dependency install | Copy the dependency manifest first (C12-L10) |
| `dive` says efficiency is 100 percent for a huge image | Efficiency measures waste, not size | Use the per-layer sizes to find bulk |
| "Optimised" image fails in staging only | A test covered the happy path but not the native dependency | Run the full test suite and a request through the optimised image |

**Debugging the lab check.** `FAIL slim: recorded size (...) matches the image (...)` means the image was rebuilt after the measurement or you edited the CSV; re-run `measure.sh` for that variant. `FAIL best size reduction is N percent` means none of your variants is yet 50 percent smaller; look at `docker history` to see what is left. `FAIL baseline row present` means the first row's variant name must be exactly `baseline`.

## 10. Best practices

- **Measure first, change second, measure again.** Keep the commands in a script and the numbers in version control.
- **Change one thing at a time** so that you know what helped.
- **Start with the build** (multi-stage, runtime dependencies only, `.dockerignore`, specific `COPY`), then the base image.
- **Choose a base for the team** as much as for the number: compatibility, debuggability, who patches it.
- **Clean up in the same layer** that creates the mess; use cache mounts for package caches.
- **Prefer glibc-based small images** (slim, distroless, chiseled) unless Alpine has been tested with every dependency.
- **Write down the debugging procedure** before adopting an image without a shell.
- **Compare vulnerability counts only for scans on the same day,** and count fixable high and critical findings, not the total.
- **Report compressed and uncompressed size separately,** and say what "cold" means.
- **Re-measure when the base updates.** The best choice today is not guaranteed next year.

## 11. Knowledge check

Answers are in `exercises/L17_answers.md`.

1. **(Multiple choice)** A Dockerfile has `RUN wget big.tar && tar xf big.tar` followed by `RUN rm big.tar`. What is true of the final image? a) The tarball's size is recovered  b) The tarball remains in an earlier layer, so the image is not smaller  c) The build fails  d) Only the `tar` output is stored

2. **(Multiple choice)** Which base is the usual correct choice for a statically linked Go binary that needs nothing else? a) a full Debian image  b) `scratch` (with CA certificates copied in if needed)  c) an Alpine image with a compiler  d) the .NET SDK image

3. **(Conceptual)** Explain what musl and glibc are and why a Node.js native module can work on `node:22-slim` and fail on `node:22-alpine`.

4. **(Calculation)** A baseline image is 800 MB and an optimised image is 120 MB (illustrative figures). Compute the reduction as a percentage, and say whether the lab target of 50 percent would be met.

5. **(Scenario)** A team wants to adopt distroless for all services this month. List three things they must prepare first, and one situation in which you would advise them to keep a slim image.

6. **(Scenario)** You pull an image three times and get 4 s, 4 s and 41 s. The first two are suspiciously fast. List two possible explanations and describe how to take a valid cold-pull measurement.

7. **(Conceptual)** Why can a single `RUN apt-get update && apt-get install ... && rm -rf /var/lib/apt/lists/*` produce a smaller image than the same three commands in three `RUN` instructions? What is the cost of putting many unrelated commands in one `RUN`?

8. **(Conceptual)** Distinguish compressed from uncompressed image size, say which one determines network time on a pull and which one determines disk use, and name a command that shows each.

9. **(Practical)** Write the commands to (a) list the layers of `orders:slim` with their sizes, and (b) print the `dive` efficiency summary in a script so that a pipeline step can fail if efficiency is too low. Say what `dive` reads to decide.

## 12. Practical assignment

**Scenario.** The Brewbase platform lead needs to reduce deployment time to the branch offices, but the on-call team must still be able to debug. Complete **C12-LAB17** and write the recommendation the lead will read.

**Requirements.**

1. `results.csv` has one baseline row and at least three variant rows, produced by `measure.sh`, with measured values for size, layers, pull time and start time. CVE columns are filled if Trivy is installed, otherwise they read `n/a`.
2. Every variant starts and answers `/healthz` (health `ok`).
3. At least one variant is 50 percent or more smaller than the baseline by the size you recorded.
4. `REPORT.md` (at least 80 words, at most 300) states your recommendation for `orders-api` and one rejected alternative, with the trade-off in terms of **debuggability and compatibility**, not only size. It states whether sizes are compressed or uncompressed, and notes the limits of your measurement (number of repetitions, network, date).
5. For the `.NET` `inventory-api` (stretch): write a multi-stage Dockerfile with a chiseled runtime and describe, without measuring, what you expect to differ and why.
6. `bash check.sh` prints PASS for every check.

Acceptance: all checks pass, and the report makes a recommendation that a colleague could act on without asking you questions. Hints: `exercises/L17_hints.md`. Reference solution: `exercises/L17_solution.md`.

## 13. Lesson summary

- An image's bulk comes from the base, build tools left behind, install caches and an over-generous `COPY`. Layers only add, so deleting later never recovers space.
- Families: full, slim, Alpine (musl, BusyBox), distroless, chiseled, scratch. Each trades size and attack surface against compatibility and debuggability.
- Reduce bulk in this order: multi-stage and runtime-only dependencies, a precise `COPY` and `.dockerignore`, clean up in the same layer, then the base image.
- Measure six things: local size, compressed size, layers, wasted bytes, vulnerability count and times (pull, build, start). Use the same commands before and after, a cold cache for pulls, and repeat.
- Change one thing at a time, verify behaviour, then write the trade-off.
- Do not optimise past the point where the team cannot debug, where dependencies break, or where the saving does not matter.

**Next:** C12-L18 hardens the images you just shrank: non-root users, dropped capabilities, read-only filesystems, and scanning with Trivy.

## 14. Further learning

All optional.

- **Docker: Building best practices** (Docker Inc.): multi-stage builds, base image choice, pinning and `.dockerignore`. https://docs.docker.com/build/building/best-practices/
- **Docker documentation** (Docker Inc.): the build and storage sections cover layers, cache mounts and `docker system df`. https://docs.docker.com/
- **Trivy documentation** (Aqua Security, open source): scanning images and reading the results. https://trivy.dev/
