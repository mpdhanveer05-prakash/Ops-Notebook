# C11-LAB27 Halve the Brewbase monorepo pipeline

> Lesson: [C11-L27 Pipeline optimisation](../../lessons/L27_Pipeline_Optimisation.md) · Tier: `saas-free` · Cost: free on a public GitHub repository · About 150 minutes · Status: draft; the model and checks were run, the workflows were not

## Objective

Start from a monorepo workflow that builds and tests every Brewbase component on every push in about 25 minutes. Measure it, then apply caching, path filters (change detection), a DAG and test sharding. Success: a change to `web` alone completes in under 5 minutes, a full run is at least 40 percent faster than the baseline, and a before/after table with run links is committed.

## Environment and cost

A free GitHub account and a public practice repository that contains the four Brewbase components (`orders-api`, `inventory-api`, `web`, `worker`) with their lock files and a `scripts/smoke.sh`. If you do not have the components, use any monorepo of two or more projects and adapt the folder names; the method is the same. Locally: Bash and Python 3 for the model and checks. Free.

The 25-minute baseline is a design target for the provided workflow with real components; your measured numbers will differ. The job-graph models shipped with the lab use assumed minutes, not measurements.

## Prerequisites

Sections 1 to 8 of C11-L27; the CI lessons for the four components.

## What you start with

`bash setup.sh` creates `~/c11-lab27` with `.github/workflows/monorepo.yml` (the slow baseline), `model/baseline.json`, `model/optimised.json` and `critical_path.py`.

## Steps

1. `bash setup.sh`, `cd ~/c11-lab27`, then `python3 critical_path.py model/baseline.json model/optimised.json --compare` and read the critical paths.
2. **Measure the baseline (manual).** Push the baseline workflow to your practice repository. Run it at least five times for each scenario: a full run (change to a shared file) and a change to `web/` only. Record median and slowest run from `gh run list` or the Actions UI, and per-job durations from `gh run view <id> --json jobs`.
3. Build your own model JSON from the real durations (copy the format of `model/baseline.json`) and find the real critical path.
4. Apply the optimisations one commit at a time, measuring after each: (a) change detection with per-component jobs, (b) a DAG with `needs`, (c) dependency caches (`cache:` in the setup actions with `cache-dependency-path`), (d) the Docker layer cache (`cache-from` and `cache-to`, a scope per image), (e) test sharding for `orders-api` (`--shard=i/N` with a matrix), (f) a concurrency group that cancels superseded runs except on `main`, plus `timeout-minutes`. The reference is `files/solution/.github/workflows/monorepo.yml`; its SHAs are placeholders that you must replace with real commit SHAs.
5. Check each cache: read the log lines that say a cache was restored or not found, and measure cold, warm and partial runs.
6. Push twice in quick succession and confirm the first run is cancelled. Confirm a deployment-style job (if you add one) is not.
7. Write `RESULTS.md`: a before/after table with run links (full run cold, full run warm, web-only change, two quick pushes), the critical path before and after, the cache hit rate, and one optimisation you tried and rejected with the data.
8. `bash check.sh`.

## Validation

```bash
bash check.sh
```

It checks the workflow for the seven features (dependency cache, Docker layer cache, change detection, a DAG with at least three `needs`, matrix sharding, concurrency with cancellation, timeouts), that the job-graph model meets the targets (full run at least 40 percent faster; web-only under 5 minutes), and that `RESULTS.md` has a before/after table. The real measurements and run links are manual evidence that a reviewer checks.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Cache never restored | Wrong `cache-dependency-path`, key changes each run | Read the log; point to the real lock file |
| Required check pending | Workflow-level path filter | Use change detection and an always-run gate job |
| Change-detection job fails on a new branch | No previous commit | Treat a failed `git diff` as "all changed" |
| Shards run no tests | Wrong shard syntax for the test runner | Compare summed counts with the unsharded run |
| Run not cancelled | Different concurrency group per run | Group by `github.ref` |

## Cleanup

```bash
bash cleanup.sh
```

Delete the practice repository on GitHub when finished.

## Stretch goals

- Compare `type=gha` and `type=registry` Docker caches.
- Add an autoscaled ephemeral runner to remove queue time (see C15 and C23).
- Rebuild the same optimisation in GitLab CI (`rules: changes`, `needs`, `cache: key: files`) and compare.
