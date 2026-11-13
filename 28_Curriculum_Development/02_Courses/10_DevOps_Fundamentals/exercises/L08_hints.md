# C10-L08 The DevOps family - security, reliability and operations: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the calculations</summary>

Change failure rate is failing changes divided by all changes: 18 ÷ 240. The board's catch rate is the failures it raised a question about divided by all failures. For a rate by type, divide the failures of that type by the number of changes of that type (190, 38 and 12). Note where the failure categories (migration, configuration, code, environment) do not map cleanly onto the three change types, and say what you assumed.
</details>

<details>
<summary>Hint 2: the five questions</summary>

Speed: use the median and 90th percentile waits from the data, and compare with the theory in section 7.2. Catches: use the catch rate. Where and who: who reviewed the failing changes, and who did not? Batching: what does a weekly cadence do to batch size? Evidence: what does the pipeline record today, and what would it need to?
</details>

<details>
<summary>Hint 3: reading the proposal critically</summary>

The proposal removes the slow board, which the data support. But look at the rest: what do the data say about migrations, about configuration changes made on servers, and about what the pipeline checks today? Removing a control without putting automated controls and early expert review in its place moves risk instead of removing it.
</details>

<details>
<summary>Hint 4: a risk-tiered policy</summary>

Three paths. Standard: routine pipeline releases and flag changes, peer review plus automated checks, no board. Normal: migrations and payment-flow changes, expert review in the pull request, a rehearsal on production-sized data, a rollback plan. Emergency: fast path, a named incident commander, review within a stated time. For each path, say who approves, what the pipeline enforces and what evidence is recorded.
</details>

<details>
<summary>Hint 5: measures and gaming</summary>

Name three metrics from the DORA set (change lead time, change failure rate, failed deployment recovery time are good fits for this question) with a threshold that would make you revisit the policy. A safeguard against gaming: read the metrics as a trend for the team's own use, never compare teams by raw numbers, and check that "failure" is defined by the customer impact, not by whether someone filed a ticket.
</details>
