# C11-L28 Ship orders-api like production: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the canary analysis always passes even when BAD_CONFIG_KEY is set</summary>

Check the Prometheus query in the analysis script. A common mistake is querying the wrong label — `job="orders-api"` instead of `job="orders-api-canary"`. If the query selects both canary and stable traffic, the error rate is diluted and never crosses the threshold. Use `rate(http_request_errors_total{job="orders-api-canary"}[2m]) / rate(http_requests_total{job="orders-api-canary"}[2m])` and verify in the Prometheus UI that the canary metric exists and has the right label before running the pipeline.
</details>

<details>
<summary>Hint 2: the automated rollback deploys the wrong (broken) digest</summary>

The `known-good.json` file is being updated before the canary analysis completes. Move the `known-good.json` update to the `PROMOTE` step, not the `DEPLOY` step. Only update it after the canary has passed all analysis windows and reached 100%. If you update it at deploy time, a failed canary will have already overwritten the previous good digest.
</details>

<details>
<summary>Hint 3: the security stage blocks on a known false positive</summary>

Examine the scan report to identify the CVE or finding. If it is a false positive (a vulnerability in a test-only dependency or a base image component not reachable at runtime), add a time-limited exception: a `.trivyignore` or `.grype.yaml` file with the CVE ID, an expiry date, and a justification comment. The gate should fail on critical findings without an exception; with a time-limited exception the pipeline passes while the team tracks the finding.
</details>

<details>
<summary>Hint 4: the DORA metrics are not being emitted</summary>

The pipeline must emit structured events at two points: at the start of the production deploy (record the commit SHA and start time), and at the end (success or rollback, with the finish time). A simple implementation: `curl -X POST https://events.internal/deploy -d '{"sha":"...","status":"success","ts":"..."}' >> events.log`. The DORA metric calculations then read from this event log. Verify by checking that the event log file exists and contains events from the last run.
</details>
