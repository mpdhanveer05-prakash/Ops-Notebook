# C16-L06 Choosing a compute model for each Brewbase component: reference solution

The arithmetic was computed with Python on the author's machine on 2026-11-13 using the Examplecloud prices from lesson section 5.2 (invented prices, not a provider's). The decisions are judgements; other well-argued answers are acceptable.

## Part 1: the two walks

**Event consumer.** State? No (points live in PostgreSQL). Short, event-driven, tolerant of a cold start? Yes: 80 ms of work per event, bursts after the peaks, nobody waits on the result. Result: **function** (or a small container job triggered by the queue if the queue product cannot trigger functions).

**Read API (`GET /points/{customer}`).** State? No. Short event-driven work? No: it is a steady API with a person waiting for the response, so cold starts matter. Special OS? No. Many services with a platform team? No. Result: **managed container service**, which can run a single small copy with a minimum of one.

## Part 2: cost of the event consumer

- Per event as a function: 0.20 / 1,000,000 + 0.25 GB x 0.08 s x 0.0000167 = 0.0000002 + 0.000000334 = **0.000000534**.
- Per month: 30,000 events x 0.000000534 = **0.016** (about two cents).
- As an always-on container with 0.25 vCPU and 0.5 GB: (0.25 x 0.000012 + 0.5 x 0.0000013) x 3,600 x 730 = **9.59** per month.
- Conclusion: for this sporadic workload the function is hundreds of times cheaper (9.59 / 0.016 is about 600). The break-even is far away; price is not the deciding factor, the database connection limit is.

## Part 3: ADR 0002

```markdown
# ADR 0002: Compute for the loyalty points service
Status: accepted

## Context
The service consumes about 30,000 order.confirmed events a month in bursts (80 ms CPU, 150 MB each) and exposes a read API at about 2 requests per second. Team of three, no platform engineer. Examplecloud prices (illustrative): the consumer costs 0.016 per month as a function and 9.59 as an always-on container.

## Decision
The event consumer runs as a function triggered by the managed queue, with a concurrency limit of 10 and a connection pooler in front of PostgreSQL. The read API runs on the managed container service with a minimum of one copy.

## Alternatives considered
1. Both as one container service: simpler to build, but pays 9.59 a month for a consumer that is idle most of the time and scales poorly to bursts.
2. Both as functions: the read API is steady and latency-sensitive, so cold starts would be visible to staff at the till.
3. Managed Kubernetes: no justification for a cluster with two small services.

## Consequences
Easier: near-zero idle cost for the consumer, no patching of either component. Harder: two deployment styles, a pooler to run or buy, per-service monitoring. Risk: a burst of 500 events could open 500 database connections without the concurrency limit. Revisit if events exceed 3 per second on average (function cost passes the VM-like break-even) or if cold starts exceed the SLO.
```

## Part 4: operational burden

The provider patches the function runtime, the container platform and the database. The team is paged for application errors (failed events in the dead-letter queue, a rising error rate on the read API) and for pooler saturation. Nobody patches an operating system.

## Marking

| Criterion | Evidence |
|---|---|
| Two separate models justified by the tree | Part 1 |
| Arithmetic shown | Part 2: events, cost per event, monthly cost for function and container |
| ADR with four headings, two alternatives, revisit trigger, a number | Part 3 |
| Burden paragraph | Part 4 |
| Prices labelled | "Examplecloud (illustrative)" appears in the ADR |

Common weak answers: choosing Kubernetes without a reason; ignoring the database connection limit; giving the container cost without the memory term; presenting invented prices as real.
