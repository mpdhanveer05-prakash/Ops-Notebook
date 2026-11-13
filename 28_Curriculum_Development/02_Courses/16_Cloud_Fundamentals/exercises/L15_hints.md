# C16-L15 Troubleshooting: Brewbase cannot read or write its data: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the runbook table</summary>

Build it from the exact messages you collected in the lab, not from memory. One row per message. In the Evidence column name a file or command (the client log line, `run/db.log`, `run/store.log`, `policy.json`, `config.env`, the connection count). Keep the Fix column to one sentence, and put the guard rail in the Alert column.
</details>

<details>
<summary>Hint 2: choosing and injecting a fourth fault</summary>

Easy to inject and easy to diagnose: restart the database stand-in with a different `--password` (a rotated credential); set `POOL_TIMEOUT_S` very low so that even a healthy pool times out; add a rule structure to `policy.json` that does not match the prefix you intend (for example `receipt/` instead of `receipts/`); or generate a presigned URL with `presign.py --offset-s -4000`. Make sure the symptom is different from the three in the lab.
</details>

<details>
<summary>Hint 3: diagnose from messages only</summary>

Write down the client message, then the matching server log line, before you change anything. For a password problem the server log says `bad password`; for a policy typo the store returns 403 and `Access Denied: principal worker may not put ...` shows the exact key it evaluated, which exposes the prefix mismatch.
</details>

<details>
<summary>Hint 4: extending check.sh</summary>

Add one more `PASS` or `FAIL` line that tests your fault directly (for example, a request that must fail before the fix and succeed after). Keep the existing checks, especially the one that proves the worker cannot write outside `receipts/`.
</details>

<details>
<summary>Hint 5: the monitoring plan</summary>

Use a table: Fault, Signal, Threshold, Data source, Who is paged. Use ratios where you can (connections in use divided by the limit; 4xx divided by all requests), because absolute numbers depend on traffic. Add the age of the oldest pending order as a fifth, business-level row.
</details>
