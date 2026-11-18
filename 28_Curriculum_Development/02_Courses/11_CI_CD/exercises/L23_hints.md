# C11-L23 Practical assignment: hints

Try the task first. Open one hint at a time.

<details><summary>Hint 1: a p99 rule</summary>

Add a `p99` query to `queries()` with `histogram_quantile(0.99, ...)` and an `errors` check against a count, not a ratio. Add them to the dictionary returned by `collect()`, then add two `if` blocks in `evaluate()`. Add selftest cases with `p99` and `errors` values that trip each rule on its own.
</details>

<details><summary>Hint 2: the business signal</summary>

Orders created: `sum(increase(http_requests_total{job="orders-api",track="canary",method="POST",path="/orders",code="201"}[40s]))`. Compare orders divided by requests for canary and stable. Load from `run-k6.sh` only does `GET /orders`, so extend `load.js` with an occasional `POST` before this signal means anything. Decide what the rule does when there are no orders at all: treat it as inconclusive, not as a pass.
</details>

<details><summary>Hint 3: a BAD_CONFIG_KEY build</summary>

`./build-image.sh v4-badconfig BAD_CONFIG_KEY=true` makes every `/orders` request answer 500. Release it with `./canary.sh release v4-badconfig`. The error-ratio rule should abort at the first step; check which verdict text appears.
</details>

<details><summary>Hint 4: a wrong label must fail</summary>

Run `python3 analyze.py --job orders` (the wrong job name). You should get `FAIL: no data for the canary`, exit status 1. If it passes, find where an empty result is turned into a number.
</details>

<details><summary>Hint 5: the design page</summary>

Use `canary_stats.py steps` for the requests per step, `zero` for the sample needed for your error threshold, and `detect` for the smallest regression you can tell apart. State plainly: "this canary can detect X and cannot detect Y".
</details>
