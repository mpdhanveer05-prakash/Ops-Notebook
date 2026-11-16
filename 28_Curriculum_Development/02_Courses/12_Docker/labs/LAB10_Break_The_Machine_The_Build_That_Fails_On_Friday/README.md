# C12-LAB10 Break the machine: the build that fails on Friday

> Lesson: C12-L10 Diagnosing failed and slow builds · Tier: `local-containers` · Cost: free · About 90 to 120 minutes · Status: draft

## Objective

A small repository has six seeded build faults and a `ci.sh` that builds, runs and smoke-tests the image. Using only what `ci.sh` prints, find and fix each fault at its cause, record the warm-build time, and write a short report with one preventive CI check per fault. Success: a clean build, a healthy container and a warm build under 20 seconds.

## Environment and cost

Ubuntu 24.04 with Docker Engine and BuildKit. Public base image `node:26-alpine` only. No accounts, no secrets, no cost. About 150 MB of image download.

## Prerequisites

C12-L10 read (sections 4.1 to 4.9); C12-L06 (triage) and C12-L07 to L09 (Dockerfiles, cache, BuildKit).

## Tools and versions

Docker Engine with BuildKit, Bash, `curl`, `file`, `od`. Record `docker version`. **Status of this lab:** the scripts were syntax-checked and the static checks (all fail after `setup.sh`, all pass after `solution.sh`) were run offline with Git Bash on Windows. `ci.sh`, the build, the health status and the warm-build timing have **not** been run against a real Docker daemon, on Ubuntu 24.04 or in CI. The foreign-architecture fault is a synthetic ELF header; on a host with QEMU emulation registered for that architecture it behaves differently.

## What you will build

```text
~/c12-lab10/repo/
  ci.sh                         the simulated CI job (builds, runs, smoke-tests)
  .dockerignore                 repository-root ignore file
  shared/greeting.json          used by the service
  services/orders/              the service, its Dockerfile, entrypoint script, config, tools/
  report.md                     YOU create this: six entries (message, proof, fix, preventive check)
```

## Steps

1. **Create the broken repository.**

   ```bash
   bash setup.sh
   ```

2. **Run the CI job** and read only the first error.

   ```bash
   bash ~/c12-lab10/repo/ci.sh
   ```

3. **Work the five questions** from the lesson (which step, what message, what the builder saw, what differs, smallest test). Change one thing at a time and re-run. Do not read the seeding code in `setup.sh`; read the repository files only when the message points at them.

4. **Run `ci.sh` until it prints `SMOKE OK`,** then run it **twice more** and note how long the last run takes and whether the `npm ci` step shows `CACHED` (use the `--progress=plain` output the script already produces).

5. **Fix the repository, not only your machine.** Add whatever file makes the fix survive a fresh checkout (the line-ending fault needs one).

6. **Write `~/c12-lab10/repo/report.md`** with six entries as in the lesson, section 12, each with a preventive check that a machine runs.

7. **Check your work.**

   ```bash
   bash check.sh
   ```

## Validation

`check.sh` runs six static checks that simulate the faults offline: every `COPY` source exists inside the context named in `ci.sh`; no `COPY` source is hidden by `.dockerignore`; `npm ci` runs before any `COPY . .`; the entrypoint has LF endings and a `.gitattributes` pins `*.sh`; a non-root `USER` is paired with `chown` on `/app/data`; the `HEALTHCHECK` target is not a foreign-architecture binary. With Docker it also runs `ci.sh` twice, requires the second run under 20 seconds and the `npm ci` step to be `CACHED`. `check.sh` fails right after `setup.sh` and passes after the fixes or `solution.sh`. It does not read `report.md`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `check.sh` passes the static part but `ci.sh` still fails | The static checks are heuristics | Trust the build output; read the message again |
| The foreign-binary fault never shows | QEMU emulation for that architecture is registered on your host | Unregister it, or use the `file`/`od` evidence in the static check |
| `port is already allocated` on 3010 | An earlier lab container still runs | `docker rm -f c12-lab10-orders` |
| Second run is slow although `npm ci` is `CACHED` | The image is large or the machine is slow | Look at which step takes the time with `--progress=plain` |
| `git add --renormalize` says not a git repository | The lab folder is not under Git | Run `git init` in `~/c12-lab10/repo` for the exercise, or skip that command |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Turn the six preventive checks into a single `preflight.sh` that exits non-zero on any of them, and run it before `docker build` in `ci.sh`.
- Add `docker build --check` to the preflight.
- Rebuild for a second platform with `docker buildx build --platform linux/arm64` and see which fault, if any, comes back.
