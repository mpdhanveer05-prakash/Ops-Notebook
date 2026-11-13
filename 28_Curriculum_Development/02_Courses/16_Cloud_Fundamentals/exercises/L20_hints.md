# C16-L20 Scalability and elasticity: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from measurements, not guesses</summary>

Run the load once with the starter (no policy) and read `autoscaler.log`: the `sample` lines give `avg_ms` and `requests` every 2 seconds. Find the idle latency (about 120 ms in the author's runs), the latency when the system is saturated, and the moment latency starts to rise. Your scale-out threshold should sit clearly above idle and well below saturation.
</details>

<details>
<summary>Hint 2: the shape of decide()</summary>

Return a larger number if `now - last_change >= COOLDOWN_OUT_S` and `avg_ms > SCALE_OUT_MS`; return a smaller one if `now - last_change >= COOLDOWN_IN_S` and `avg_ms < SCALE_IN_MS`; otherwise return `current`. The loop already clamps the answer to the minimum and maximum. A step policy (two replicas for a very large breach) helps with steep spikes.
</details>

<details>
<summary>Hint 3: avoiding flapping on the way down</summary>

Latency drops as soon as a replica is added, even though the load is still high, which makes the scale-in rule true too early. Add a condition that shows load really fell: the request rate per replica is `(requests / 5) / current` (the window is 5 seconds). Scale in only if that rate is below a value you chose from the measurements (a replica handles about 10 requests per second here).
</details>

<details>
<summary>Hint 4: the harder profile</summary>

Copy `run_test.sh` and change the `--profile` argument (`seconds:orders-per-second` pairs) and the `--out` file name. Expect some loss at the start of a steep spike, because a new replica needs a few seconds to pass probes: this is warm-up. If failures are high, lengthen nothing; shorten the scale-out cooldown or use a bigger step.
</details>

<details>
<summary>Hint 5: the connection-limit note</summary>

Maximum replicas times connections per replica must not exceed the database limit: `max <= limit / connections per replica = 20 / 4 = 5`. With a maximum of 10 you would need 40 connections. With a minimum of 1 you lose redundancy (one replica failure is a total outage) and you pay a cold-start delay when load returns.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

- Each number has a measurement behind it?
- Out threshold above in threshold, with a dead band?
- Scale-in slower than scale-out?
- One experiment that changes a single number, with before and after results?
- Both load profiles stay within 2 to 6 replicas?
</details>
