# C16-L23 Troubleshooting: the failover that did not happen: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the arithmetic script</summary>

Put the three configurations in a list of dictionaries (name, path, interval, timeout, unhealthy, healthy). For each, detection is `interval * unhealthy` and rejoin is `interval * healthy`. Print one line per service with both numbers. The timeout adds at most one timeout per probe to a failing check; mention it, but keep your headline number to interval times threshold, as in the lesson.
</details>

<details>
<summary>Hint 2: what is wrong with each configuration?</summary>

`web`: ask whether a probe of `/` can fail when the site is broken, and how long 30 s x 3 takes, and what a healthy threshold of 1 allows. `orders-api`: the numbers are fast; look at what `/readyz` checks. `inventory-api`: the probe is right, but compare its detection and rejoin times with the speed of the other services; a healthy threshold of 10 means a recovering backend waits a long time to come back, so capacity is reduced for a long time after every blip.
</details>

<details>
<summary>Hint 3: the cascade</summary>

If `/readyz` of `orders-api` fails whenever `inventory-api` is down, what happens to every `orders-api` instance at the moment inventory fails? What does the balancer then have in rotation? Compare the customer's experience with an application that accepts the order and marks the stock reservation as pending (C16-L21). Change what `/readyz` checks.
</details>

<details>
<summary>Hint 4: the DNS budget</summary>

Use the formula in section 4.4: detection plus TTL plus extra caching (plus the time to change the record, which you can treat as zero here). To get below two minutes (120 s) you must reduce at least two of the three terms. Which is cheapest to change? What does a shorter TTL cost (more DNS queries, more load on the authoritative servers, less protection from a DNS outage that lasts longer than the TTL)?
</details>

<details>
<summary>Hint 5: a checkable prevention rule</summary>

A good rule contains a number or a condition that a script could test: "every load-balancer health check must use a path ending in /readyz, state interval and unhealthy threshold, and have interval x threshold of at most 30 seconds; no read-after-write flow may use a replica; the pipeline runs the zone-loss drill and fails above 5 percent failed requests".
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

Does the script run and print six numbers that match the document? Is there a specific setting named in each review? Is the cascade named and fixed? Is every term of the DNS formula visible in your arithmetic? Can a script test your prevention rule?
</details>
