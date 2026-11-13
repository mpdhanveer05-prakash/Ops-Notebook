# C16-L06 Choosing a compute model for each Brewbase component: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: two components, two walks</summary>

Treat the event consumer and the read API as separate components and walk the decision tree twice. Ask the questions in order: state? short event-driven work? special OS needs? many services and a platform team? Write the answer to each question, not just the final box.
</details>

<details>
<summary>Hint 2: the consumer's numbers</summary>

Events per month are given (30,000). Per event: price per request plus memory (GB) times duration (seconds) times the GB-second price. Multiply by the events. For the container: (vCPU x vCPU-second price + GB x GB-second price) x 3,600 x 730.
</details>

<details>
<summary>Hint 3: bursts matter more than averages</summary>

30,000 events a month is about 0.011 events per second on average, but they arrive in bursts after the peaks. Ask what a burst does to the database: how many events could be processed in parallel, and what is the connection limit?
</details>

<details>
<summary>Hint 4: the read API</summary>

2 requests per second all day is a steady load, near the break-even region for a function with these parameters. Compare with a small always-on container and look at latency (cold starts) as well as price.
</details>

<details>
<summary>Hint 5: writing the ADR</summary>

Context: the workload and the numbers. Decision: one plain sentence per component. Alternatives: what you did not choose and one reason tied to this workload. Consequences: what gets harder (for example a pooler to manage) and the revisit trigger (for example "if events pass 3 per second average").
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

Two separate models; arithmetic shown; four headings; two alternatives; a revisit trigger; burden paragraph naming who patches and who is paged; no invented real prices.
</details>
