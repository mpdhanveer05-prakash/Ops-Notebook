---
id: C12-L10
course: C12
module: C12-M3
title: Diagnosing failed and slow builds
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C12-L09]
environment: local-containers
cost: "Free. Public images only; no accounts and no paid services."
tools: ["Docker Engine with BuildKit on Ubuntu 24.04", "Bash", "Git (for the line-ending section)"]
diagrams: []
labs: [C12-LAB10]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Diagnosing failed and slow builds

## 1. Lesson introduction

It is Friday at 16:30 and the Brewbase pipeline is red. The error on the screen is three lines long and ends with `"/shared/greeting.json": not found`. The developer who owns the service is on a train. Last Friday a different build went green but took twenty minutes. The week before that an image built fine and then crashed at start-up with a message about a missing file that was clearly in the repository. Nothing in the Dockerfile looked wrong to anyone who read it.

Build problems share a property that makes them feel harder than they are: the error message names a symptom at the point where the builder gave up, and the cause is usually somewhere earlier or elsewhere, such as the directory the build was started from, a line in an ignore file, the operating system that checked out the code, or the CPU architecture of a file that was copied in. This lesson gives you a short method for finding the cause, and a catalogue of the six causes behind most failing and slow builds, so you can recognise each from its message.

You will learn how the build context and `.dockerignore` produce `COPY` failures, how to measure a context that is too big, why a cache that never hits is almost always a cache-busting input, how ownership and `USER` combine into "permission denied", why a Windows checkout can break a Linux script, how a wrong-architecture binary shows up, how network problems appear inside `RUN`, and how to read BuildKit output and build history. The lab then gives you a repository with six seeded faults and nothing but the CI messages to go on.

**The problem this lesson solves:** build failures cost time because people re-run and tweak instead of reading. A fixed method plus a map from message to cause lets you find the fault in minutes and prevent the repeat.

## 2. Prerequisites

- C12-L09: BuildKit, Buildx, build checks, `--progress=plain`.
- C12-L07 and C12-L08: the build context, `.dockerignore`, `COPY --chown`, layer caching and `USER`.
- C12-L06: the container triage order and the start-up errors (CRLF, execute bit, wrong architecture). This lesson looks at the same failures from the build side.
- Basic Git knowledge (see C09-L01) for the line-ending settings.

**Self-check:**

1. What is the build context? (The directory, given as the last argument of `docker build`, that the builder can read; `COPY` cannot reach outside it.)
2. Why does a change in an early layer re-run all later layers? (Each layer's cache key includes its parent's key.)
3. What does exit code 127 mean for a container? (The command inside was not found.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose build failures caused by context, `.dockerignore`, missing files, permissions and platform mismatches.
2. Identify why a build is slow or never hits the cache using `--progress=plain` output and the context size.
3. Fix images that build but fail at run time because of `USER`, file ownership or line endings.

## 4. Conceptual explanation

### 4.1 A method: five questions, in order

When a build fails or is slow, answer these in order. Each narrows the search and none needs a guess.

1. **Which step?** Run with `docker build --progress=plain .` and find the first step marked `ERROR` (or the slow step). Everything before it succeeded; everything after it never ran.
2. **What exactly does the message say?** Copy it whole. Distinguish a *builder* failure (`failed to solve`, `COPY failed`, `not found`) from a failure *inside* a `RUN` command (the command's own output, followed by `did not complete successfully: exit code: N`).
3. **What did the builder see?** Which directory was the context, what does `.dockerignore` hide, which platform is the build for? Many failures are "the file is not where the builder looks".
4. **What differs from the machine where it works?** Operating system (line endings), CPU architecture, network (proxy, DNS), user, Docker or Buildx version, files that are not in Git.
5. **What is the smallest change that tests my theory?** Change one thing, rebuild, and read the result. Two changes at once teach nothing.

For a failing `RUN`, a sixth step often helps: reproduce the command by hand in a throwaway container from the image state just before it (`docker run --rm -it IMAGE sh`, using the image of the previous stage, or add `--target` to stop one stage earlier).

### 4.2 `COPY failed: file not found` and the build context

The most common error text, in several wordings depending on the BuildKit version, is a variant of:

```text
ERROR: failed to solve: failed to compute cache key: failed to calculate checksum of ref ...: "/shared/greeting.json": not found
```

It means: the path in a `COPY` (or `ADD`) does not exist **in the build context**, as seen by the builder. There are three reasons.

**The context is the wrong directory.** The context is the last argument of `docker build`, not the location of the Dockerfile. With `docker build -f services/orders/Dockerfile services/orders`, the context is `services/orders`, and `COPY shared/greeting.json ...` looks for `services/orders/shared/greeting.json`. A file one level up, outside the context, can never be copied, and writing `../shared/...` is refused. The fix is to change the context to a directory that contains everything (often the repository root: `docker build -f services/orders/Dockerfile .`) and write the `COPY` paths relative to that root (`COPY services/orders/server.js ./`). With Compose, the same thing is `build: { context: ., dockerfile: services/orders/Dockerfile }`.

**The file is hidden by `.dockerignore`.** A file that matches a pattern in the context's `.dockerignore` is removed from the context before the build, so a `COPY` that names it fails with the same "not found" message, even though the file is plainly on disk. Remember the placement rule: BuildKit reads `.dockerignore` from the **root of the context**. If you change the context to the repository root, the root's `.dockerignore` applies and a `.dockerignore` next to the Dockerfile in a subfolder is ignored (unless you use a Dockerfile-specific ignore file named `<Dockerfile name>.dockerignore` next to the Dockerfile; check your Buildx version's documentation). An ignore file that was harmless with the old context can start excluding source files when the context moves.

**The file is not in the checkout.** It is generated, untracked, or created by a step that CI did not run. Confirm with `git status` and `git ls-files`.

A quick offline pre-flight that catches the first two reasons without calling Docker is the `copycheck.sh` script in section 7. The authoritative test is what the builder says; the script is a fast first look.

### 4.3 Huge build contexts

If the build starts with a long pause at `transferring context`, the context is large. BuildKit transfers only what the build needs where it can, but a broad `COPY . .` makes everything relevant, and older flows send the whole directory. The progress line shows the size, for example `=> => transferring context: 412.31MB`. Causes:

- `node_modules`, `bin`, `obj`, `target`, `.venv` or similar dependency and build folders;
- `.git` (it can be large, and it changes on every commit, which also busts the cache);
- test data, database dumps, logs, local virtual machine images, or the output of previous builds;
- a context set to a very high directory (your home folder, or a mono-repository root) when only one subfolder is needed.

Measure instead of guessing:

```bash
du -sh .                              # total size on disk, ignores .dockerignore
du -sh * .[!.]* 2>/dev/null | sort -h | tail -n 8   # the biggest top-level items
```

For the *exact* set the builder will see, build a throwaway image that copies the context and lists it:

```dockerfile
FROM busybox
COPY . /ctx
RUN du -ah /ctx | sort -h | tail -n 15
```

Run `docker build --progress=plain --no-cache -f Dockerfile.ctx .` and read the output. Anything that appears there and should not ship belongs in `.dockerignore`. An allow-list style also works: ignore everything with `*` and re-include only what you need with `!server.js` lines, which keeps new junk out by default.

### 4.4 Why the cache never hits

From lesson L08 you know the rule: a step is reused if its instruction, its inputs and its parent are unchanged. When a build that should be fast re-runs expensive steps every time, look for the **input that changes on every build** and sits above those steps. The usual suspects:

- **An early `COPY . .`** before the install step. Any edit anywhere invalidates the install.
- **A file that changes on every build and is copied early.** Build stamps (`build-info.txt` with a timestamp), generated version files, coverage output, `.git`, logs, editor swap files. File *modification times* do not count, but *content* does, so a file rewritten with a new timestamp inside it changes the checksum.
- **An `ARG` that changes on every build, declared early** (`ARG BUILD_DATE`, `ARG GIT_SHA`). Any step that references it, and every step after, is invalidated. Declare such arguments late, immediately before the `LABEL` that uses them.
- **`RUN` commands that embed the current time or a random value** in their text.
- **A new builder or a new CI runner:** the cache is empty, which is not a defect in the Dockerfile. Distinguish "never hits" from "starts cold" by running the same build twice on the same machine.

To find the culprit, run the build twice with `--progress=plain` and look at the first step that is *not* `CACHED` the second time. The step just above it, usually a `COPY`, has an input that changed. Use `git status --short` and `ls -la` on the files that `COPY` names to see which one is rewritten.

### 4.5 "Permission denied" after `USER`

Two different problems produce the same words.

**At build time:** after `USER node`, a `RUN` that writes to a root-owned directory fails (`mkdir: cannot create directory`, `EACCES`). Instructions that need root must come before `USER`, or the directories must be created and handed over first.

**At run time:** the service starts as the unprivileged user and cannot write where it needs to (`/app/data`, a log directory, a cache folder). Files copied by plain `COPY` are owned by root, and `WORKDIR` creates directories as root. The tools you have:

- `COPY --chown=user:group src dest` sets ownership of copied files at copy time (no extra layer, unlike `RUN chown -R`).
- `COPY --chmod=755 script dest` sets the mode, which also fixes a missing execute bit on Windows checkouts.
- `RUN mkdir -p /app/data && chown user:group /app/data` before `USER` creates a writable directory.
- For data that must survive the container, use a volume and make sure its initial ownership matches the user's UID.

A note on `chown -R` in a separate `RUN`: it works but copies every affected file into a new layer, so on large trees `--chown` at copy time is both smaller and faster.

### 4.6 Wrong architecture and `exec format error`

A binary compiled for one CPU architecture cannot run on another. During a build it appears as `exec format error` in a `RUN` step that executes the foreign binary, or later when a container starts. Typical sources: a compiled file copied from a laptop of a different architecture, a downloaded tool whose URL names the wrong architecture (`...linux-amd64.tar.gz` on an `arm64` builder), or a base image pulled for another platform (`FROM --platform=linux/amd64 ...` pinned in the Dockerfile). Diagnose with `file path/to/binary` (it prints the architecture), `uname -m` on the build host, `docker buildx imagetools inspect IMAGE` for the base image's platforms, and `docker image inspect -f '{{.Os}}/{{.Architecture}}' IMAGE`. Fix by building the binary inside the Dockerfile (multi-stage), downloading the right artifact using `TARGETARCH`, or targeting the right `--platform`. If emulation is registered the step may work but be very slow, which then looks like a performance problem.

### 4.7 Line endings from Windows checkouts

Git can convert line endings on checkout. On Windows, `core.autocrlf=true` (a common default in installers) checks files out with CRLF line endings. A shell script copied from such a checkout into a Linux image has a carriage return after every line, including `#!/bin/sh\r`, and fails at run time with `no such file or directory` or with odd errors such as `$'\r': command not found`. The build itself succeeds, which is why this fault is found late.

Prevention belongs in the repository, not in each developer's settings. A `.gitattributes` file at the root overrides `core.autocrlf` for the files you name:

```text
*.sh text eol=lf
Dockerfile text eol=lf
*.yaml text eol=lf
```

`text eol=lf` tells Git to store and check out those files with LF endings on every platform. After adding the file, existing checkouts need a renormalise (`git add --renormalize .`) and a new commit. Detection: `file script.sh` says "with CRLF line terminators", or the loop in section 7. As a last line of defence a Dockerfile can strip the carriage returns (`RUN sed -i 's/\r$//' /entrypoint.sh`), but that hides the problem for the next person who edits the file; fix the repository.

### 4.8 Network failures during `RUN`

Steps such as `npm ci`, `apt-get install` or `dotnet restore` need the network. When they fail, the message comes from the tool (`ETIMEDOUT`, `Temporary failure resolving`, `Could not resolve host`, `407 Proxy Authentication Required`), not from Docker. Think in three layers:

- **DNS.** The build container uses the daemon's DNS settings. In some corporate and VPN setups the host's resolver is not reachable from the container network. Test: `docker run --rm alpine:3.20 nslookup example.com`. If that fails, the Docker daemon needs DNS servers configured (`"dns": [...]` in `/etc/docker/daemon.json`).
- **Proxy.** Behind a proxy, builds need proxy settings. Docker recognises predefined build arguments `HTTP_PROXY`, `HTTPS_PROXY` and `NO_PROXY` (and lower-case forms) that are available to `RUN` without declaring them and, by default, are not saved in the final image configuration: `docker build --build-arg HTTPS_PROXY=http://proxy.example.invalid:3128 .`. Client or daemon proxy configuration can also inject them automatically.
- **Network mode.** `docker build --network=host` runs the build steps in the host's network namespace instead of an isolated one. It can bypass a bridge or firewall problem, at the price of weaker isolation: steps can reach services on the host, and the build becomes less reproducible. Use it to *diagnose* ("does it work on the host network?") rather than as a permanent fix.

A package repository that is temporarily down, or a pull that hits registry rate limits, looks like a network failure too. Check the exact URL and status in the tool's output before changing anything.

### 4.9 Reading BuildKit output and build history

Default output is a compact, animated view that hides most text. For diagnosis use `--progress=plain`. A plain log has one block per step:

```text
#8 [build 4/6] RUN npm ci --omit=dev
#8 0.512 npm error code EUSAGE
#8 ERROR: process "/bin/sh -c npm ci --omit=dev" did not complete successfully: exit code: 1
```

Read it as: step number `#8`, the stage and its position (`[build 4/6]`), the instruction, then timestamped lines of the command's own output, then the error summary with the exit code. The number in brackets tells you which line of the Dockerfile to look at. `CACHED` after a step number means a cache hit. `transferring context` lines show the context size. Durations at the end of a step show where the time went.

Recent Buildx versions also record builds so you can look back: `docker buildx history ls` lists recent builds, and `docker buildx history logs REF` replays one build's log. This is useful when the failure happened in CI on a persistent builder, or when you closed the terminal. The command set is newer than the basic build commands, so check `docker buildx history --help` on your version before relying on it.

## 5. Architecture and working principles

### 5.1 From message to cause

Use this table as the index to the rest of the lesson. The wording of messages varies with versions, so match on the *shape*.

| What you see | Stage | Most likely cause | Where in this lesson |
|---|---|---|---|
| `failed to compute cache key ... "/x": not found` | Build | `COPY` path not in the context: wrong context directory, or hidden by `.dockerignore` | 4.2 |
| Long pause at `transferring context`, large MB figure | Build | Context contains dependency folders, `.git`, data | 4.3 |
| Every build re-runs `npm ci` or `dotnet restore` | Build (slow) | Early `COPY . .`, a file or `ARG` that changes on every build | 4.4 |
| `permission denied` or `EACCES` in a `RUN` after `USER` | Build | Root-owned directory, instruction that needs root placed after `USER` | 4.5 |
| Build passes, container exits with `permission denied` or `EACCES` on a write | Run | Files or directories owned by root, process runs as non-root | 4.5 |
| `exec format error` | Build or run | Binary or base image for another architecture | 4.6 |
| Build passes, container exits `no such file or directory` for a script that exists | Run | CRLF line endings in a shell script | 4.7 |
| `Could not resolve host`, `ETIMEDOUT`, `407` | Build (`RUN`) | DNS, proxy, or network mode | 4.8 |

### 5.2 Why faults appear one at a time

A repository can contain several independent faults, but you only see the first, because the builder stops at the first failing step and later steps never run. Fixing one reveals the next, which feels like the problem keeps moving. It is the same mechanism as the restart loop hiding the first error in lesson L06. Two consequences for how you work: expect a chain, and do not conclude after the first fix that you are finished. Run the *whole* pipeline again, including the run-time smoke test, because faults of the "builds fine, fails when it runs" kind (permissions, line endings, a foreign binary used by a health check) only show up there. A build that goes green is not the same as an image that works, so a good pipeline starts the container and checks it, as the lab's `ci.sh` does.

The faults can also interact. Moving the build context to the repository root (to fix a missing file) activates a different `.dockerignore`, which may now hide a file that was visible before; and a `COPY . .` that was cheap with a small context becomes expensive with the whole repository as context, so the context change can create a cache problem as well. When a fix produces a new, different failure, that is normally a sign the fix was right and uncovered the next fault, not that the fix was wrong.

### 5.3 Making faults fail early in CI

Most of the causes above can be caught before a person sees a red build:

- Run `docker build --check` (L09) first; it takes seconds.
- Run a cheap context pre-flight such as `copycheck.sh` (section 7) or the throwaway context-listing build.
- Keep a `.gitattributes` that pins line endings, and add a CI step that fails if any `*.sh` file contains a carriage return.
- Build with `--progress=plain` in CI, so logs are readable by someone who was not at the keyboard.
- Run the built image once with a smoke test and a health check; do not stop at a successful build.
- Track two numbers per pipeline over time, the context size and the warm-build time, so a regression is noticed on the day it happens. A budget with an alert is better than a person remembering.
- Build for every platform you ship (`--platform`), at least on the main branch, so architecture mismatches fail in CI and not on a customer's machine.

## 6. Real-world engineering examples

All of these are illustrative scenarios, not measurements of real companies.

**Example 1: the Monday bug that was a Friday commit (scenario).** A developer on a Windows laptop edits `docker-entrypoint.sh`, and Git on that machine checks the file out with CRLF line endings. CI on Linux builds the image without error. The container exits at once in staging with `no such file or directory`. The team spends half a day suspecting the base image. A teammate runs `file docker-entrypoint.sh` and sees "CRLF line terminators". The fix is the file conversion; the prevention is `.gitattributes` plus a CI check that fails on any carriage return in `*.sh`.

**Example 2: the context that ate the pipeline (scenario).** A mono-repository build takes minutes before the first step because `docker build` is started at the repository root and `.dockerignore` is missing. The context contains every service, the Git history and a folder of test fixtures. Adding an allow-list ignore file (`*`, then `!services/orders/**` and `!shared/**`) shrinks what the builder sees; the same change stops unrelated services' edits from invalidating this image's cache.

**Example 3: the cache that was busted by a timestamp (scenario).** A pipeline step writes `build-info.txt` containing the current time into the source tree, and the Dockerfile copies the whole tree before installing dependencies. Every build changes the checksum of the copied tree, so the install runs every time. Two fixes work: copy the manifests and install first, and add the stamp to the image through a late `ARG` and `LABEL`, or ignore the file.

**Example 4: the health check that was a foreign binary (scenario).** A team vendors a small `probe` binary built on a developer's `arm64` laptop and uses it as the health check in an `amd64` image. The container starts and then reports `unhealthy` forever, and the health log says `exec format error`. The service was fine all along. The fix is to ship a script, or to build the probe in a build stage for the right `TARGETARCH`.

## 7. Technical demonstration

Commands are for **Ubuntu 24.04** (the scripts also ran under Git Bash on Windows on the authoring machine). What was **verified**: the two scripts below were run against the lab's seeded repository and printed the output shown (marked "verified output"). What was **not** verified: all Docker and Buildx commands and every output labelled illustrative, because Docker was not installed on the authoring machine.

### 7.1 An offline `COPY` pre-flight

Save as `copycheck.sh`. It reads the `COPY` lines of a Dockerfile and checks each source against a context directory and its `.dockerignore`. It is deliberately simple: it understands plain paths and directory prefixes, not every `.dockerignore` pattern, and skips wildcards and `.`.

```bash
#!/usr/bin/env bash
# copycheck.sh DOCKERFILE CONTEXT_DIR
set -u
df="${1:?usage: copycheck.sh DOCKERFILE CONTEXT_DIR}"
ctx="${2:?usage: copycheck.sh DOCKERFILE CONTEXT_DIR}"
ignore="$ctx/.dockerignore"
bad=0
while read -r line; do
  read -r -a words <<< "${line#COPY }"
  args=()
  for w in "${words[@]}"; do case "$w" in --*) ;; *) args+=("$w") ;; esac; done
  n=${#args[@]}
  [ "$n" -ge 2 ] || continue
  for ((i = 0; i < n - 1; i++)); do
    src="${args[$i]%/}"
    case "$src" in .|*"*"*) continue ;; esac
    if [ ! -e "$ctx/$src" ]; then
      echo "MISSING   $src (not found under context '$ctx')"; bad=1; continue
    fi
    if [ -f "$ignore" ]; then
      while read -r pat; do
        pat="${pat%/}"; [ -n "$pat" ] || continue
        if [ "$src" = "$pat" ] || [ "${src#"$pat"/}" != "$src" ]; then
          echo "IGNORED   $src (matched '$pat' in .dockerignore)"; bad=1
        fi
      done < <(tr -d '\r' < "$ignore")
    fi
  done
done < <(grep -E '^COPY ' "$df" | grep -v -- '--from=')
[ "$bad" -eq 0 ] && echo "OK: every COPY source exists and is not ignored"
exit "$bad"
```

Run it on the lab repository in its broken state. The Dockerfile copies `shared/greeting.json`, but the CI build uses `services/orders` as the context:

```bash
bash copycheck.sh services/orders/Dockerfile services/orders
```

```text
MISSING   shared/greeting.json (not found under context 'services/orders')
```

(verified output). That matches the BuildKit message for the same fault. Now suppose you changed the context to the repository root and rewrote the paths. A Dockerfile that names `services/orders/config/`, checked against the root `.dockerignore` that lists `services/orders/config`:

```text
IGNORED   services/orders/config (matched 'services/orders/config' in .dockerignore)
```

(verified output). This is the second fault in the chain: the file exists, and the ignore file hides it.

### 7.2 Find CRLF scripts

```bash
find . -name '*.sh' | while read -r f; do
  [ "$(tr -cd '\r' < "$f" | wc -c)" -gt 0 ] && echo "CRLF: $f"
done
```

```text
CRLF: ./services/orders/docker-entrypoint.sh
```

(verified output on the lab repository). `tr -cd '\r'` deletes everything except carriage returns, and `wc -c` counts what is left. This works the same on any POSIX system; `grep` on some Windows-based shells silently ignores carriage returns, which is why the count is more reliable here. Fix:

```bash
sed -i 's/\r$//' services/orders/docker-entrypoint.sh
printf '*.sh text eol=lf\n' > .gitattributes
git add --renormalize . && git status --short
```

### 7.3 See what is in the context, and its size

```bash
du -sh .
cat > Dockerfile.ctx <<'EOF'
FROM busybox
COPY . /ctx
RUN du -ah /ctx | sort -h | tail -n 15
EOF
docker build --progress=plain --no-cache -f Dockerfile.ctx . 2>&1 | grep -E 'transferring context|/ctx'
```

```text
#3 [internal] load build context
#3 transferring context: <size>
#5 ... <size>   /ctx/<largest item>
```

Illustrative shape. If the biggest entries are `node_modules`, `.git` or data files, add them to `.dockerignore` and run it again; the sizes should fall. Remove `Dockerfile.ctx` afterwards.

### 7.4 Find the step that breaks the cache

```bash
docker build --progress=plain -t demo:1 . 2>&1 | tail -n 20      # first build
docker build --progress=plain -t demo:1 . 2>&1 | grep -v CACHED | grep -E '^#[0-9]+ \['   # second build: steps that did not hit
```

```text
#6 [4/7] COPY . .
#7 [5/7] RUN npm ci --omit=dev
```

Illustrative. On an unchanged tree every step should be `CACHED`. The first non-`CACHED` step, here `COPY . .`, has an input that changed between two runs of the "same" build. List the candidates with `git status --short` and `ls -l` of files that are rewritten (a build stamp, generated file, log). Fix by moving the install above the copy, or by ignoring the file.

### 7.5 Ownership at copy time

A fault and its fix side by side:

```dockerfile
# fault: files owned by root, process runs as node
COPY server.js ./
USER node

# fix: ownership at copy time, and a writable directory created before USER
COPY --chown=node:node server.js ./
RUN mkdir -p /app/data && chown node:node /app/data
USER node
```

To see ownership inside an image: `docker run --rm --entrypoint sh IMAGE -c 'ls -ld /app /app/data; id'`. Illustrative output before the fix: `drwxr-xr-x ... root root ... /app` and `uid=1000(node)`. The process (UID 1000) can read `/app` but not create entries in it.

### 7.6 Look at past builds

```bash
docker buildx history ls
docker buildx history logs <build-ref>
```

Both commands depend on your Buildx version; if they are missing, update Buildx or use `--progress=plain` and keep the log as a CI artifact.

## 8. Hands-on lab

**C12-LAB10: Break the machine: the build that fails on Friday** (tier: local-containers, free, about 90 to 120 minutes). Full instructions: `labs/LAB10_Break_The_Machine_The_Build_That_Fails_On_Friday/README.md`.

Summary: `setup.sh` creates a small repository with six seeded build faults (wrong context, an over-eager `.dockerignore`, a cache-busting copy, a CRLF entrypoint, root-owned files with a non-root `USER`, and a foreign-architecture binary used by the health check) and a `ci.sh` that builds, runs and smoke-tests the image. You work only from what `ci.sh` prints, fix each fault, and record your warm-build time. Success: a clean build, a healthy container and a warm build under 20 seconds.

Quick start (Bash on Linux with Docker Engine):

```bash
cd labs/LAB10_Break_The_Machine_The_Build_That_Fails_On_Friday
bash setup.sh                  # creates ~/c12-lab10/repo
bash ~/c12-lab10/repo/ci.sh    # read the first error, fix, repeat
bash check.sh                  # PASS/FAIL/SKIP lines; exits non-zero if anything fails
```

Do not read the seeding code in `setup.sh` or the files in `~/c12-lab10/repo` before you have a theory from the messages; the aim is to practise from symptoms. `solution.sh` applies the six reference fixes, and `cleanup.sh` removes everything. Without Docker, `check.sh` runs static checks that simulate each fault offline (and fails right after setup, passes after the fixes); the build and run checks print `SKIP` and are not verified.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| You fix one error and a different one appears | Faults are chained; the builder stops at the first | Keep going; re-run the full pipeline including the container smoke test |
| `not found` for a file that exists on disk | Wrong context directory, or the file matches `.dockerignore` | Print the context (section 7.3); check the context argument and the ignore file at its root |
| You added `../` to a `COPY` path | `COPY` cannot leave the context | Move the context up and adjust the paths |
| A `.dockerignore` next to the Dockerfile has no effect | The ignore file is read from the root of the context | Put it in the context root, or use a Dockerfile-specific ignore file where supported |
| Build always re-installs dependencies | `COPY . .` before the install, or a stamp file / `ARG` above it | Copy manifests, install, then copy source; ignore stamps; declare `ARG`s late |
| Container exits with `permission denied` on a write | Root-owned directory, non-root user | `COPY --chown`, `mkdir` and `chown` before `USER` |
| `exec format error` | Foreign-architecture binary or base image | `file` it; build it in the Dockerfile or use `TARGETARCH` |
| `no such file or directory` for an existing script | CRLF line endings | Convert; add `.gitattributes` |
| `Could not resolve host` in `RUN` | DNS or proxy | Test DNS in a container; pass proxy build arguments; try `--network=host` only to diagnose |
| `--network=host` "fixed" the build and you left it in CI | The isolated network was the problem, but now the build is less isolated | Fix the cause (DNS, proxy), keep isolation |

**Debugging the lab check.** `FAIL COPY source(s) not found in the build context '<dir>': <path>` is the offline version of the BuildKit `not found` message; read `<dir>` as the context and `<path>` as the file. `FAIL npm ci step was not CACHED on the second run` means something above the install changed between the two runs: find it as in section 7.4.

## 10. Best practices

- **Answer the five questions in order** and change one thing at a time.
- **Use `--progress=plain` for diagnosis and in CI logs.**
- **Know your context.** Say it out loud: "the context is X, the ignore file is at X/.dockerignore".
- **Keep the context small** with `.dockerignore`; an allow-list style prevents surprise growth.
- **Order instructions by volatility** and keep build stamps and changing `ARG`s late or out of the copy.
- **Set ownership at copy time** (`COPY --chown`, `--chmod`) and create writable directories before `USER`.
- **Build in the image what has to run in the image**; do not copy binaries built elsewhere.
- **Pin line endings in the repository** with `.gitattributes`, and fail CI on CRLF in shell scripts.
- **Smoke-test the container** in the pipeline, not only the build.
- **Diagnose network problems with the narrowest tool** (DNS test, proxy arguments); treat `--network=host` as a probe, not a fix.
- **Record the context size and the warm-build time** so regressions show up early.

## 11. Knowledge check

Answers are in `exercises/L10_answers.md`.

1. **(Multiple choice)** The CI job runs `docker build -f services/orders/Dockerfile services/orders`. The Dockerfile contains `COPY shared/greeting.json ./`, and `shared/` sits at the repository root. What is the build's context, and what happens?
   a) The repository root; it succeeds  b) `services/orders`; the copy fails with "not found"  c) `services/orders`; Docker finds the file by searching upwards  d) The directory of the Dockerfile; it succeeds

2. **(Multiple choice)** Which change lets the second build skip `npm ci`?
   a) Moving `COPY . .` above `npm ci`  b) Copying `package.json` and the lock file first, then `npm ci`, then the rest  c) Using `--no-cache`  d) Adding `--network=host`

3. **(Conceptual)** A `COPY config/ ./config/` fails with "not found" although `config/` is in the repository. Give two different explanations and the command or check that distinguishes them.

4. **(Scenario)** A pipeline's build step takes a long time before it prints the first step, and the log says `transferring context: 1.8GB`. List three likely causes and the fix for each.

5. **(Scenario)** The build succeeds. The container exits at once with `exec /docker-entrypoint.sh: no such file or directory`, although `docker run --rm --entrypoint sh IMAGE -c 'ls /docker-entrypoint.sh'` lists it. Diagnose, give the confirming command and the permanent fix.

6. **(Predict the output)** After `USER node`, the Dockerfile has `RUN mkdir /app/uploads`. What happens, and what is the fix?

7. **(Conceptual)** Why can an `ARG GIT_SHA` declared on line 2 make every build slow, and where should it be declared instead?

8. **(Command reading)** What does `docker build --network=host .` change, and why is it a poor permanent fix for "Could not resolve host"?

9. **(Practical)** Write a `.gitattributes` that forces LF for shell scripts and Dockerfiles, and the two commands that apply it to an existing repository.

## 12. Practical assignment

**Scenario.** The Brewbase CI pipeline for the orders service is red, the owner is away, and the release is tomorrow. You only have the messages that `ci.sh` prints. Complete **C12-LAB10**.

**Requirements.**

1. `ci.sh` completes with `SMOKE OK`: the image builds from a clean checkout and the container is healthy.
2. All six faults are fixed at their cause (not worked around): the context, the ignore file, the copy and cache order, line endings (including a `.gitattributes`), ownership for the non-root user, and the health-check probe.
3. A second run of `ci.sh` finishes in under 20 seconds and the `npm ci` step is `CACHED`; record the measured warm time.
4. You wrote a short report (`report.md`) with, for each fault, the message you saw, the cause you proved and how you proved it, the fix, and one CI check that would have caught it before a person did.
5. `bash check.sh` prints PASS for every executed check.

Acceptance: `check.sh` passes, and the report names a *preventive check* for each of the six faults that does not depend on a person remembering. Hints: `exercises/L10_hints.md`. Reference solution: `exercises/L10_solution.md`.

## 13. Lesson summary

- Answer five questions: which step, what message, what the builder saw, what differs from where it works, what is the smallest test.
- `COPY` sees only the build context, which is the last argument of `docker build`; `.dockerignore` lives at the context root and hides paths; both produce the same "not found".
- Measure context size; keep `.git`, dependency folders and data out.
- A cache that never hits has a changing input above the expensive step: an early `COPY . .`, a stamp file, a changing `ARG`.
- `COPY --chown` and `--chmod` set ownership and mode at copy time; create writable directories before `USER`.
- `exec format error` means a binary or image for another architecture; build in the image or use `TARGETARCH`.
- CRLF line endings break Linux scripts at run time; pin endings with `.gitattributes`.
- Network failures in `RUN` are DNS, proxy or network-mode problems; `--network=host` is a probe.
- Faults come in chains and some show only at run time, so smoke-test the container.

**Next:** the following module builds on these images; with building and build debugging in hand, you can connect and run them as a system.

## 14. Further learning

All optional.

- **Docker: Building best practices** (Docker Inc.): `.dockerignore`, cache and ownership guidance. https://docs.docker.com/build/building/best-practices/
- **Docker documentation** (Docker Inc.): the build context, BuildKit output and Buildx history references. https://docs.docker.com/
- **DevOps Directive Docker Course** (Sid Palas): a free project-based course with a debugging module. https://github.com/sidpalas/devops-directive-docker-course
- **dive** (Alex Goodman, open source): inspect layers to see what each step added. https://github.com/wagoodman/dive
