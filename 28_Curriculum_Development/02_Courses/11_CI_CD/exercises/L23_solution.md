# C11-L23 Practical assignment: reference solution and marking notes

## analyze.py additions

```python
# in queries():
"p99": f"histogram_quantile(0.99, sum by (le) (rate(http_request_duration_seconds_bucket{{job=\"{job}\",track=\"{track}\"}}[{w}])))",
# in evaluate(), after the error ratio rule:
if canary.get("p99") is not None and canary["p99"] > 1.0:
    reasons.append(f"p99 {canary['p99']:.3f}s > 1.0s")
if errors > 5:
    reasons.append(f"{errors:.0f} 5xx responses in the window (> 5)")
```

Business signal: orders per request for the canary must be at least half of stable's; with no orders on either side the verdict is INCONCLUSIVE, never PASS. Selftest cases: one that trips only the p99 rule, one that trips only the error-count rule (many requests, ratio below 1 percent, more than five errors: for example 2,000 requests and 8 errors), and one where the business signal is missing.

## Expected results

| Release | Verdict | Step |
|---|---|---|
| v2 (good) | PASS at 5, 25, 50, 100 | promoted |
| v3-slow (`INVENTORY_LATENCY_MS=800`) | FAIL: p95 above threshold (p99 stays under 1 s with this latency) | aborted at 5 percent |
| v4-badconfig (`BAD_CONFIG_KEY=true`) | FAIL: error ratio 1.000 | aborted at 5 percent |

`python3 analyze.py --job orders` (wrong label) must print `FAIL: no data for the canary` and exit 1.

## Design page (what a good one contains)

- **Signals and thresholds:** error ratio at most 1 percent; p95 at most 300 ms and at most twice stable plus 50 ms; p99 at most 1 s; more than five 5xx in the window fails; orders per request at least half of stable's.
- **Steps and bake:** 5, 25, 50, 100 percent, 40 seconds in the lab (minutes in production), the last step before 100 held longer.
- **Sample size:** at 80 requests per second the 5 percent step gives 160 requests per bake; 299 zero-error requests are needed to show an error rate below 1 percent, so this canary proves gross failure only; a regression from 1 to 3 percent needs about 605 requests per side, which the 25 percent step (800) provides.
- **Abort and retry:** fail aborts; inconclusive extends at most twice, then aborts; Prometheus unreachable counts as a failure after two retries.
- **Claim:** "detects broken or slow builds at the first step; does not detect a small regression at 5 percent".

## Marking

| Criterion | Points |
|---|---|
| New rules implemented with selftest cases that pass | 3 |
| Business signal with a defined no-data behaviour | 3 |
| Three releases behave as specified | 3 |
| Wrong label fails the analysis | 3 |
| Design page: correct numbers from `canary_stats.py` and an honest claim | 3 |

Pass: 12 of 15 with no zero in the first or third criterion.
