# C16-L01 From a back-office server to the cloud: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: Part A, a method for classifying</summary>

For each system ask the five questions in order: can the customer provision it alone, without a ticket? Is it reachable over the network by many kinds of client? Is it a shared pool, with isolated slices? Can capacity grow and shrink quickly? Is use metered and billed by use? Write yes or no beside each. Any "no" means it is not cloud under this definition. Say which characteristic fails.
</details>

<details>
<summary>Hint 2: Part A, the tricky ones</summary>

System 2 (university) and system 4 (dedicated rental) both fail self-service. System 5 is the opposite trap: no public provider is involved, but all five characteristics can hold, so it is a private cloud. System 3 is a SaaS product: the customer self-serves and is metered by storage used.
</details>

<details>
<summary>Hint 3: Part B, finding where owning wins</summary>

Make the peak smaller or shorter, or the normal load closer to the peak. For example set the normal load to 20 units. Then used = (20 x 168 x 50) + (24 x 168 x 2) unit-hours. Multiply by the metered price and compare to INR 6,00,000. Find the normal load at which the two costs are equal if you like.
</details>

<details>
<summary>Hint 4: Part C, make it Brewbase-specific</summary>

Name the component each time: sessions or cache in `orders-api` for architecture; `postgres` for backups; the credentials used by the `worker` for identity; "festival promotion" for cost discipline; the undocumented set-up in the IT manager's head for knowing your system.
</details>

<details>
<summary>Hint 5: Part D, testable wording</summary>

A criterion is testable if a reviewer can answer yes or no. "Backup is reliable" is not testable. "A restore of the orders database into a new instance succeeded on a recorded date and took under 60 minutes" is. Put a number, a date or an observable fact in each criterion.
</details>
