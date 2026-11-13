# C16-L24 How cloud pricing works: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Do not open a calculator yet. Write each design as a list of meters: for each component, which dimension is it (time, capacity, requests, GB-months, data transfer, fixed fee) and what quantity will it have per month? The files `design_single_vm.json` and `design_two_zone.json` already contain such lists; read them as a model of what to write.
</details>

<details>
<summary>Hint 2: matching sizes across providers</summary>

Ignore instance names. Find a general-purpose VM with about 2 vCPU and 8 GB of memory in each calculator. Use Linux, on-demand, one region (pick one geography, such as a region in India or in Europe, and use the same for every provider). Write down the exact size name you chose.
</details>

<details>
<summary>Hint 3: finding hidden costs in a calculator</summary>

Hidden costs are separate line items you must add yourself: public IPv4 address, load balancer (fixed plus data processed), NAT gateway (hours plus GB processed), snapshots, log ingestion and storage, cross-zone data. If the calculator has no obvious place for one, search the service list for "NAT", "IP address", "monitoring" or "logging", and note in the assumptions if a meter could not be modelled.
</details>

<details>
<summary>Hint 4: cost per 1,000 orders</summary>

Monthly total divided by orders per month, multiplied by 1,000. For 150,000 orders and a total of T, the formula is `T / 150000 * 1000` (or `T / 150`). Show the formula and the result with two decimals.
</details>

<details>
<summary>Hint 5: budget and tags</summary>

Tags: `app=brewbase`, `env=prod|staging|dev`, `owner=<team>`, optionally `expires=<date>` for temporary resources. Budget: one alert at, for example, 80 percent of actual spend and one at 100 percent of forecast spend, sent to a shared mailbox. Explain who acts on each alert.
</details>
