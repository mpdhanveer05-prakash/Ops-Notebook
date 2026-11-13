# C16-L20 Scalability and elasticity: reference solution

Everything below was run on 2026-11-13 on the author's machine (Windows Git Bash, CPython 3.13) with the lab's `autoscaler_reference.py`. Timing varies from run to run, so your sequences and percentages will differ. Not run on Ubuntu 24.04.

## Part 1: the lab profile

Baseline with the starter (no policy): `failed_pct` 47.97, with average latency rising from about 120 ms to about 3,000 ms.

Reference policy: `SCALE_OUT_MS = 200`, a step to +2 above 800 ms, `SCALE_IN_MS = 160` **and** a per-replica request rate below 4 per second, `COOLDOWN_OUT_S = 5`, `COOLDOWN_IN_S = 6`, minimum 2, maximum 6, loop interval 2 s.

Result: `2 -> 3 -> 4 -> 3 -> 2`, direction changed once, `failed_pct` 0.0. `check.sh` printed six PASS lines.

The core of `decide()`:

```python
def decide(current, avg_ms, requests, now, last_change):
    per_replica_rate = (requests / 5.0) / max(1, current)
    if now - last_change >= COOLDOWN_OUT_S:
        if avg_ms > STEP_BIG_MS:
            return min(MAX_REPLICAS, current + 2)
        if avg_ms > SCALE_OUT_MS:
            return min(MAX_REPLICAS, current + 1)
    if now - last_change >= COOLDOWN_IN_S and avg_ms < SCALE_IN_MS and per_replica_rate < IDLE_RATE_PER_REPLICA:
        return max(MIN_REPLICAS, current - 1)
    return current
```

## Part 2: the harder profile

Profile `6:3,6:16,20:6,30:16,30:3` (804 orders in total), run through a copy of `run_test.sh` with `--out load2.json`:

```text
scaled 2 -> 3 (avg 396 ms over 59 requests)
scaled 3 -> 5 (avg 2086 ms over 141 requests)
scaled 5 -> 6 (avg 1031 ms over 175 requests)
scaled 6 -> 5 (avg 117 ms over 88 requests)
scaled 5 -> 4 (avg 115 ms over 30 requests)
scaled 4 -> 3 (avg 116 ms over 30 requests)
scaled 3 -> 2 (avg 114 ms over 30 requests)
load result: {"total": 804, "failed": 58, "stale_reads": 0, "failed_pct": 7.21, ...}
```

Failures (58, 7.21 percent) occurred in a 9-second window at the first steep rise, before new replicas were ready; the second rise (16 per second after a 6-per-second phase) was absorbed because the policy had already scaled to 5 and 6. The count went up through 3, 5 and 6 and down one at a time to 2. Direction changed once.

## Part 3: `tuning.md` (what to include)

| Number | Value | Evidence |
|---|---|---|
| Scale-out threshold | 200 ms | Idle latency about 120 ms; saturation above 2,000 ms; queuing visible from about 200 ms |
| Big-step threshold | 800 ms | Latency above this meant the replicas were far behind; add two |
| Scale-in threshold | 160 ms plus a rate below 4 per replica | Latency right after a scale-out is low even when load is high; the rate check shows load really fell (a replica handles about 10 per second) |
| Scale-out cooldown | 5 s | About the time for a new replica to pass two probes at 0.5 s intervals plus start-up |
| Scale-in cooldown | 6 s | Removal is riskier than adding; slightly longer |

Single-change experiment (an illustration of the expected kind of result; this exact experiment was not run by the author): remove the idle-rate check so that scale-in depends on latency alone. Because latency falls as soon as a replica is added, the loop would be expected to scale in while load is still high and then scale out again. Record your own measured before and after.

## Part 4: minimum and maximum note

A minimum of 1 saves one replica's cost in quiet hours but makes any single failure a total outage and adds a start-up delay when load returns; keep 2 (in separate zones once C16-L21 is done). A maximum of 10 with 4 database connections per replica needs `10 x 4 = 40` connections; with a database limit of 20 the safe maximum is `20 / 4 = 5`. Raising the limit, pooling connections, or reducing per-replica connections would be the way to allow more replicas.

## Marking notes

- Check that each number is tied to a measurement, not copied from the reference.
- A policy that passes by setting minimum equal to maximum (no scaling) fails the replica-count criterion for the lab check.
- Penalise any solution that scales in before draining (the loop handles this; if the learner rewrote it, check).
- Accept different profiles and results; require honest reporting of failed percentages.
