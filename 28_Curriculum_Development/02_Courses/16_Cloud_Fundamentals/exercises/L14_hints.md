# C16-L14 Managed databases and choosing a data store: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: which path to use</summary>

If Docker with Compose works on your machine, use it: `bash setup.sh`, then the pause, kill, unpause and promote sequence in the README. If not, `replsim.py` produces both result files in seconds. If you can do both, compare the real loss with `rate x lag` and with the model.
</details>

<details>
<summary>Hint 2: creating lag on a laptop</summary>

A local network is too fast to show lag. Freeze the replica with `docker compose pause replica`, let the writer run for a few seconds, then kill the primary. The orders acknowledged during the pause exist only on the dead primary. A longer pause means more lost orders: lost is roughly the write rate times the pause.
</details>

<details>
<summary>Hint 3: the variation table</summary>

Change one variable per row and keep the others fixed: write rate (`--rate`), lag (`--lag-ms` or the pause length), detection time (`--detect-s`). After each run copy the numbers into a row. Then write one sentence per row that says which number moved and why: lag and rate move lost orders; detection, promotion and reconnection move failover seconds and refused orders.
</details>

<details>
<summary>Hint 4: the provider comparison</summary>

Search the provider's documentation for the multi-zone ("Multi-AZ", "high availability", "zone redundant") feature of its managed PostgreSQL. Write down: is replication synchronous, how does failover choose a new primary, how does the client find it (an endpoint name), what failover time is documented, and whether there is an SLA. Put the URL and the date you read it next to each fact. If you cannot reach the pages, write "not checked" instead of guessing.
</details>

<details>
<summary>Hint 5: the recommendation</summary>

Start from a business sentence ("losing more than a few seconds of orders is unacceptable, and a few minutes of downtime is tolerable"), turn it into numbers (RPO and RTO), and pick the cheapest topology whose measured numbers meet them. Signals to monitor: replication lag, connection count against the limit, failed health checks on the primary, age of the newest backup, storage free.
</details>
