# C11-L27 Knowledge check: answers

1. **(c) The critical path.** The longest chain of jobs that must wait for each other. The sum applies only if jobs run one after another; the longest single job is only a lower bound; runners limit parallelism but do not define the time.
2. **(c)** It includes the operating system and the hash of the lock file, so the cache is reused when dependencies are unchanged and replaced when they change. (a) never changes, so a stale cache is used forever; (b) and (d) change every run, so the cache never hits.
3. Each shard repeats the setup (checkout, restore, install). With setup S and test time T split into N shards, wall-clock is about S + T/N but work is N x S + T. Example: S = 0.5 min, T = 3 min, N = 3: wall-clock 1.5 min, work 4.5 job-minutes, compared with 3.5 min wall-clock and 3.5 job-minutes unsharded.
4. A required status check comes from a workflow; if a path filter stops the workflow from running, the check is never reported and stays pending, so the pull request cannot merge. Avoid with (1) change detection inside one always-running workflow whose jobs are skipped when not needed, plus a final gate job that always runs and is the only required check; or (2) a companion workflow with the opposite filter that reports success for the same check name.
5. Cancelling a deployment halfway can leave an environment in an undefined, partly updated state, which is worse than letting it finish. Deployment jobs get their own concurrency group with `cancel-in-progress: false` (queue instead), so they are serialised but never cancelled.
6. Critical path: A (5) then C (6) then D (2): wall-clock **13 min**; path A, C, D. Total work 5 + 3 + 6 + 2 = **16** job-minutes. Speed up **C** first (it is on the critical path); B is not, so speeding it changes nothing about the wall-clock time until C drops below B.
7. In order: (1) read the cache log line: restored or not found? (2) is the cache path or `cache-dependency-path` correct for where the lock file lives (a monorepo subfolder is the classic miss)? (3) is the key stable between runs (no run id or commit SHA in it)? Then compare step durations with and without the cache; restore time may dominate for a huge cache.
8. The filter watched only the service folders, so a change in the shared library triggered no service jobs. Safeguards: include shared paths (the library folder) in every dependant's filter or use a build tool that computes affected projects from the dependency graph; run the full pipeline on `main` and on a schedule, so a skipped check is caught within hours.
9. ```yaml
   concurrency:
     group: ci-${{ github.ref }}
     cancel-in-progress: ${{ github.ref != 'refs/heads/main' }}
   ```
10. A CI runner is created fresh for each job, so it starts with an empty Docker layer cache. Export and import the cache with BuildKit: `cache-to` and `cache-from` with `type=gha` (the GitHub Actions cache service) or `type=registry` (an image in a container registry, which also works on other CI systems). A third option is a persistent self-hosted runner whose local Docker cache survives, with the security cost of a persistent runner.
