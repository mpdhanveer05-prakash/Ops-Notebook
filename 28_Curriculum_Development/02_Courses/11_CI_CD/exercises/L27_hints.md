# C11-L27 Practical assignment: hints

<details><summary>Hint 1: measuring</summary>

Use `gh run list --workflow monorepo.yml --json databaseId,startedAt,updatedAt,conclusion` for run durations and `gh run view <id> --json jobs` for jobs. Take the median of at least five runs per scenario. Include a cold-cache and a warm-cache run.
</details>

<details><summary>Hint 2: the model</summary>

Create a JSON file like `model/baseline.json`: one entry per job with `minutes` and `needs`. For the baseline everything is one chain. Run `python3 critical_path.py yourmodel.json` and read the critical path.
</details>

<details><summary>Hint 3: one change per commit</summary>

Order that usually pays most: change detection, DAG, dependency cache, Docker cache, sharding, concurrency. After each commit run the pipeline twice (cold and warm) and record both.
</details>

<details><summary>Hint 4: rejected optimisation</summary>

Good candidates: more shards than helps (setup dominates), a cache for something cheap to rebuild, a bigger runner for a network-bound step. Show the numbers that made you revert.
</details>

<details><summary>Hint 5: guards</summary>

A guard for sharding: have each shard write its test count to a file or the job summary and add a final job that sums them and compares with a known total. A guard for filters: a scheduled workflow that runs everything.
</details>
