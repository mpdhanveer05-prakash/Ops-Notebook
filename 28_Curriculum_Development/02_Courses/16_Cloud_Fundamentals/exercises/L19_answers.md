# C16-L19 Observing cloud workloads: knowledge check answers

1. **(c) VM network traffic and CPU utilisation.** The platform measures what the hypervisor can see from outside: CPU, network, disk operations. Free disk space and memory inside the guest (a, b) need an agent running in the VM, and your application's own error count (d) must be exposed by your application.

2. **(b) `/readyz`.** The load balancer's job is to keep users away from replicas that cannot serve them, and readiness is the signal for exactly that. `/healthz` (a) only says the process is alive, so a replica that cannot reach its database would stay in rotation. `/metrics` (c) is for scrapers, and `/` (d) is neither a readiness signal nor cheap.

3. **Liveness versus readiness.** Liveness asks whether the process is alive and not stuck; if it fails, restarting the process is a reasonable reaction, and it should depend on nothing external. Readiness asks whether this instance can serve traffic now; if it fails, the instance is removed from the load balancer's rotation (not restarted) until it passes again, and it checks what the instance needs to be useful (for `orders-api`, the database).

4. **Inventory down, shared readiness.** Every replica fails readiness at the same time, so the load balancer has no healthy backend and the whole site stops answering, including parts that do not need inventory. A partial failure has become a total outage. Redesign: readiness checks only the instance's own essentials (the database); the orders operation that needs inventory returns a clear error (for example 502 or 503 with a message, or accepts the order into a queue for later reservation), and an alarm on the error rate tells operators that inventory is down.

5. **The alarm that stayed OK.** If every replica crashes at start, there are no requests and no 5xx responses, so the count never exceeds 50; with missing data treated as "not breaching", the alarm stays OK while customers see nothing. Change the missing-data setting to breaching for a service that must always receive traffic, alarm on the absence of successful requests (or on healthy backend count dropping to zero) as well, and add a synthetic check that sends a request from outside every minute.

6. **Query.**
   ```bash
   jq -r 'select(.status >= 500) | .request_id' orders.jsonl
   ```
   ```python
   import json
   for line in open("orders.jsonl"):
       r = json.loads(line)
       if r["status"] >= 500:
           print(r["request_id"])
   ```
   `-r` prints raw strings without quotes. Answers that skip blank lines or use the `status` field (not error text) are fine.

7. **Volume.** Requests per day: 20 x 86,400 = 1,728,000. Bytes per day: 1,728,000 x 250 = 432,000,000 bytes = 0.432 GB. For 60 days: 0.432 x 60 = 25.92 GB.

8. **Alerts.** Two properties of a good alert, from: actionable (a human can do something), symptom-based (users are affected), linked to a runbook, with a clear owner, and not noisy. Harmful even if correct: an alert that fires frequently and needs no action (it trains people to ignore alerts), or one that wakes someone for something that can wait until morning.
