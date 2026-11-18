# C11-L27 Practical assignment: reference solution and marking notes

## Reference workflow

`labs/LAB27_*/files/solution/.github/workflows/monorepo.yml`: a change-detection job with outputs; per-component jobs gated with `if`; a three-way matrix with `--shard`; `setup-*` caches with `cache-dependency-path`; BuildKit `cache-from` and `cache-to` with a scope per image; `needs` between jobs; a concurrency group that cancels superseded runs except on `main`; `timeout-minutes` on each job. SHAs are placeholders to replace.

## Model results (assumptions, not measurements)

| Scenario | Baseline | Optimised |
|---|---|---|
| Full run, wall-clock | 25.0 min | 7.0 min (72 percent faster) |
| Full run, work | 25.0 job-minutes | 17.0 job-minutes (32 percent less) |
| Web-only change | 25.0 min | 3.0 min |
| Critical path (optimised full run) | whole chain | setup, inventory-restore, inventory-build, inventory-test, inventory-image, smoke |

A learner's real numbers will differ: marking is on the method and the evidence, not on matching the model.

## What a good report contains

- A before/after table with medians and run links for each scenario, cold and warm.
- Critical path before and after (the .NET chain becomes the next target).
- Cache hit rate and cold-run cost.
- A rejected optimisation, for example eight shards that made the run slower because setup was 90 seconds against a 2-minute test job.
- Two guards: summed shard test counts equal the unsharded count; a nightly full run.

## Marking

| Criterion | Points |
|---|---|
| Baseline measurement (five runs per scenario, median and p95) | 3 |
| Model and critical path | 2 |
| Each optimisation measured separately with links | 4 |
| Targets met (web-only under target, full run at least 40 percent faster) | 3 |
| Rejected optimisation with data; two guards | 3 |

Pass: 12 of 15, with the two targets met.
