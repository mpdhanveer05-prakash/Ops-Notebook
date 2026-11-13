# C16-L19 Observing cloud workloads: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: reading the logs</summary>

Each line of `logs/api-1.jsonl` is one JSON object. Open each file, loop over lines, skip blank ones, and call `json.loads` inside `try/except ValueError` so a half-written final line does not crash the script. The fields you need are `ts` (seconds since 1970, a float), `status`, `ms` and `path`.
</details>

<details>
<summary>Hint 2: 10-second buckets</summary>

`int(ts // 10) * 10` gives the start of the 10-second bucket that contains `ts`. Collect `(status, ms)` pairs per bucket in a dictionary of lists, then print the buckets in sorted order.
</details>

<details>
<summary>Hint 3: excluding probes and computing p95</summary>

Skip records whose `path` is `/healthz` or `/readyz`. For the 95th percentile, sort the list of durations and take the element at index `min(len - 1, int(0.95 * len))`. An empty list gives 0 (but your buckets are never empty, because a bucket exists only when it has a record).
</details>

<details>
<summary>Hint 4: checking your totals</summary>

Count non-probe lines independently, for example with `jq -c 'select(.path != "/healthz" and .path != "/readyz")' logs/api-*.jsonl | wc -l`, and compare with the sum of your request column. If the two differ, you are skipping or double-counting something.
</details>

<details>
<summary>Hint 5: the missing-data experiment</summary>

The evaluator rereads `rules.json` every second, so you can edit it live. Stop a replica with `python minicloud.py stack kill api-1 --dir <lab dir>` (a path in Windows Git Bash form from `cygpath -m` if needed). With `notbreaching`, the state in `alerts_state.json` stays `OK`; with `breaching`, `logs/alerts.log` shows `PENDING` and then `FIRING` with the text `no data (policy breaching)`.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

- Probes excluded, and your totals match an independent count?
- The spike is visible in one bucket and the neighbouring buckets are quiet?
- The missing-data evidence shows both states and says why they differ?
- No dependence on error message wording?
- Volume arithmetic shown step by step?
</details>
