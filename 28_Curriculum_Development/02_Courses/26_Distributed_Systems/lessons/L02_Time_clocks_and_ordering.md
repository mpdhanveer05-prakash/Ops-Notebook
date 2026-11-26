---
id: C26-L02
title: "Time, clocks and ordering"
course: C26
module: C26-M1
lesson_number: 2
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

Wall-clock time seems like a reliable way to order events: "event A happened at 14:03:21.542, event B happened at 14:03:21.541, so A happened after B." In distributed systems, this reasoning fails. Clock skew between machines is typically 1–100ms and can reach seconds during NTP desync. If two machines each record an event at "14:03:21.542," there is no way to know which happened first. This lesson introduces logical clocks — Lamport clocks, vector clocks, and hybrid logical clocks — as tools to reason correctly about event ordering and causality without relying on wall time.

## 2. Prerequisites

- C26-L01: Partial failure and the fallacies of distributed computing

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain clock skew and drift and why wall-clock time cannot order events across machines
2. Compare Lamport clocks, vector clocks, and hybrid logical clocks
3. Implement Lamport and vector clocks in Python and use them to detect concurrent updates
4. Identify bugs caused by timestamps used for ordering, expiry, or leases

## 4. Conceptual explanation

### Physical clocks, NTP, and skew

Every machine has a hardware clock (crystal oscillator) that drifts at 10–100 parts per million. Without correction, a clock drifts by 50ms per hour. NTP (Network Time Protocol) corrects drift by slewing (gradually adjusting) the clock, but NTP synchronisation accuracy in a typical cloud environment is 1–10ms, with spikes to 100ms+ during network congestion.

**Wall-clock time (system time):**
- Obtained via `datetime.datetime.now()` or `time.time()` in Python
- Subject to NTP jumps (can go backwards or jump forward)
- Not safe for measuring duration within a single process

**Monotonic time:**
- Obtained via `time.monotonic()` in Python
- Guaranteed to never go backwards within a single process
- Not comparable across machines

**Consequence:** You cannot safely use `datetime.now()` to order events across two services. A later wall-clock timestamp on machine A does not mean the event happened after an earlier wall-clock timestamp on machine B.

### Happens-before and causality

Leslie Lamport (1978) defined the happens-before relation (→):
- If A and B are events in the same process, and A occurs before B, then A → B
- If A is a message send and B is the corresponding receive, then A → B
- If A → B and B → C, then A → C (transitivity)

If neither A → B nor B → A, the events are **concurrent** (we cannot determine their order).

### Lamport clocks

Each process maintains a counter. Rules:
1. Before sending a message: increment the counter
2. When receiving a message: `counter = max(local_counter, received_counter) + 1`
3. Local event: increment the counter

```python
class LamportClock:
    def __init__(self):
        self.time = 0

    def tick(self):
        self.time += 1
        return self.time

    def send(self):
        return self.tick()

    def receive(self, received_time):
        self.time = max(self.time, received_time) + 1
        return self.time
```

**Limitation:** Lamport clocks provide a total order consistent with causality, but not the inverse: a higher Lamport timestamp does not imply causality. Two events with Lamport times 5 and 7 may be concurrent (or one may cause the other — you cannot tell from the timestamps alone).

### Vector clocks

Each process maintains a vector of counters (one per process). Rules:
1. Local event: increment `V[i]` where `i` is this process's index
2. Send: increment `V[i]`, include the full vector in the message
3. Receive: `V[j] = max(V[j], received_V[j])` for all j; then increment `V[i]`

```python
class VectorClock:
    def __init__(self, process_id, num_processes):
        self.pid = process_id
        self.clock = [0] * num_processes

    def tick(self):
        self.clock[self.pid] += 1

    def send(self):
        self.tick()
        return list(self.clock)

    def receive(self, received_clock):
        for i in range(len(self.clock)):
            self.clock[i] = max(self.clock[i], received_clock[i])
        self.tick()

    def happens_before(self, v1, v2):
        """Returns True if v1 → v2 (v1 happened-before v2)"""
        return all(v1[i] <= v2[i] for i in range(len(v1))) and v1 != v2

    def concurrent(self, v1, v2):
        """Returns True if v1 and v2 are concurrent"""
        return not self.happens_before(v1, v2) and not self.happens_before(v2, v1)
```

**Power of vector clocks:** If V1 ≤ V2 component-wise and V1 ≠ V2, then event 1 happened-before event 2. If neither is ≤ the other, the events are concurrent. This tells you exactly when to flag a conflict (concurrent updates to the same data).

### Last-write-wins and lost updates

In a replicated database without vector clocks, the common conflict resolution is last-write-wins (LWW): the update with the highest timestamp wins. With clock skew:

```
Machine A writes stock=50 at t=14:03:21.600  (NTP-adjusted, real time)
Machine B writes stock=45 at t=14:03:21.580  (clock slightly behind)

LWW keeps: stock=50 (A's write wins)
But B's write was the LATER causal write (B read A's stock=50, subtracted 5)
Result: stock is now 50, not 45 — the customer's purchase was silently lost
```

Vector clocks detect this as a concurrent write (neither happened-before the other) and flag it for explicit conflict resolution instead of silently discarding one.

### Hybrid Logical Clocks

HLC (Kulkarni et al., 2014) combine physical time and logical time. The clock is `(physical_time, logical_counter)`:
- When physical time advances past the last seen time, reset the counter
- When physical time is the same, increment the counter
- Preserves real-world timestamp semantics while providing causality ordering

Used in: CockroachDB, Spanner (Truetime is a variant), YugabyteDB.

### Common clock-related bugs

| Bug | Description |
|---|---|
| **LWW inventory loss** | Two services update inventory concurrently; LWW discards the second write |
| **Lease expiry before renewal** | Lease issued with 10s TTL; clock drift means TTL expires slightly earlier on the holder's machine |
| **Idempotency key expiry** | Keys expired based on `datetime.now()`; clock jump expires keys early, causing duplicate processing |
| **Rate limiting with wall time** | "5 requests per second" using `time.time()` — a clock jump forward can permit 2× the allowed rate |

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant P1 as Process 1<br/>[V: 0,0,0]
    participant P2 as Process 2<br/>[V: 0,0,0]
    participant P3 as Process 3<br/>[V: 0,0,0]

    P1->>P1: event A [V: 1,0,0]
    P1->>P2: message(stock=50) [V: 2,0,0]
    P2->>P2: receive + event B [V: 2,1,0]
    P2->>P3: message(stock=45) [V: 2,2,0]
    P1->>P1: event C [V: 3,0,0]
    Note over P1,P3: P1's event C [3,0,0] and P2's message [2,2,0]<br/>are CONCURRENT — neither happened-before the other<br/>This is a conflict: flag for resolution
```

## 6. Real-world engineering examples

**The DynamoDB clock skew incident:** An AWS internal service stored records with wall-clock timestamps for ordering. During a minor NTP adjustment, a few machines had their clocks slewed backward by 1 second. Records written during this window were ordered incorrectly — later events appeared to happen before earlier ones. No data was lost, but a customer-facing audit trail showed events in the wrong order. The fix was to adopt HLC timestamps for the audit trail.

**Riak's vector clock implementation:** Riak (a distributed key-value store based on Amazon Dynamo) uses vector clocks to track concurrent writes to the same key. When a client reads a value from multiple replicas that have diverged, Riak returns all conflicting versions with their vector clocks. The application decides how to merge them. This "sibling resolution" design is explicit about conflicts instead of silently discarding writes. It trades complexity (the application must handle conflicts) for correctness (no silent data loss).

## 7. Technical demonstration

```python
# Python implementation of vector clocks for Brewbase stock management
# (not executed — reference implementation)

class VectorClock:
    def __init__(self, process_id, num_processes):
        self.pid = process_id
        self.clock = [0] * num_processes

    def tick(self):
        self.clock[self.pid] += 1
        return list(self.clock)

    def merge(self, received):
        for i in range(len(self.clock)):
            self.clock[i] = max(self.clock[i], received[i])
        self.clock[self.pid] += 1
        return list(self.clock)

    @staticmethod
    def happens_before(v1, v2):
        return all(v1[i] <= v2[i] for i in range(len(v1))) and v1 != v2

    @staticmethod
    def concurrent(v1, v2):
        return (not VectorClock.happens_before(v1, v2) and
                not VectorClock.happens_before(v2, v1))


# Scenario: two replicas update stock concurrently
# Replica 0: stock=50 → subtracts 5 → stock=45
# Replica 1: same starting stock=50 → subtracts 3 → stock=47
# LWW: loses one update
# Vector clocks: detects concurrent writes → merge by applying both subtractions → stock=42
```

## 8. Hands-on lab

**Lab C26-LAB02: Ordering events without trusting the clock**

A Python message-passing simulator is provided (`simulator.py`) that sends messages between three processes.

1. Run the simulator with the provided trace file. With wall-clock timestamps, process 1's stock update appears to happen before process 2's. Run the trace and show that LWW produces stock=50 (incorrect — both -3 and -5 were valid operations from stock=50; correct answer is 42).
2. Implement Lamport clocks in `lamport_clock.py` using the template from section 4. Add Lamport timestamps to all messages in the simulator. Show that the events now have a consistent total order.
3. Implement vector clocks in `vector_clock.py`. Add vector timestamps to all messages. Run the trace and show that vector clocks detect the concurrent updates (neither happens-before the other), and implement a merge that applies both deductions: stock=50-5-3=42.
4. Run the provided unit tests: `python -m pytest test_clocks.py`. All tests must pass.
5. Explain: in which real Brewbase scenario could a Lamport clock ordering be wrong in a way that vector clocks would detect? (Hint: two replicas of orders-api each decrement inventory simultaneously.)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using `datetime.now()` for event ordering across services | NTP skew causes incorrect ordering; LWW loses real updates | Use logical clocks for ordering; use wall time only for display |
| Resetting vector clock counters periodically to save space | History is lost; concurrent event detection fails | Never reset vector clock counters; use garbage collection based on acknowledged delivery |
| Using physical timestamps for distributed lock leases | Clock skew causes lock to expire on the holder before it expires for the grantor | Use monotonic clock for local TTL measurement; treat lease expiry as approximate |
| Comparing vector clocks from different processes naively | Direct integer comparison gives wrong ordering | Use the happens_before() predicate, not raw integer comparison |
| Assuming Lamport clock ordering implies causality | A higher Lamport time only means A could happen after B, not that it did | Vector clocks are required for causality; Lamport clocks give consistent total order only |

## 10. Best practices

1. **Use monotonic clocks for duration measurement** — `time.monotonic()` is safe for measuring elapsed time within a single process; `datetime.now()` is not.
2. **Never use wall-clock time to order events across services** — use logical clocks (Lamport or vector) for causality ordering; store wall time only for human-readable display.
3. **Design conflict resolution explicitly** — when using replication, decide before deployment what happens on concurrent writes: LWW (simple, may lose writes), conflict flag (complex, never loses writes), CRDTs (auto-merge for specific data structures).
4. **Document clock assumptions in lease and TTL implementations** — if a lease uses wall-clock time for expiry, document the assumed maximum clock skew and add safety margin.
5. **Use HLC for systems that need both causality and human-readable timestamps** — HLC provides happens-before semantics while remaining close to wall time, suitable for distributed databases and audit logs.

## 11. Knowledge check

1. Why is wall-clock time insufficient for ordering events in a distributed system?

   a) Wall-clock time is too imprecise; it only measures time to millisecond accuracy
   b) NTP synchronisation maintains clock accuracy to 1–10ms in typical cloud environments, with spikes to 100ms+ under network congestion; two events on different machines recorded at "the same millisecond" cannot be ordered; a machine whose clock was slewed backward by NTP will record later events with smaller timestamps than earlier events on a correctly-timed machine; this makes wall-clock ordering incorrect for establishing causality; physical timestamps are useful for display and approximate range queries but not for distributed event ordering
   c) Wall-clock time wraps around at midnight, causing comparison errors
   d) Cloud providers charge for high-resolution time queries, making wall-clock use expensive

2. Vector clocks detect concurrent writes by:

   a) Comparing the MD5 hash of two write payloads for equality
   b) Determining whether neither write's vector timestamp is less-than-or-equal-to the other's in all dimensions — if V1 ≤ V2 component-wise, then event 1 happened-before event 2 (or they are equal); if neither V1 ≤ V2 nor V2 ≤ V1, the events are concurrent (neither happened-before the other); this means they happened independently without each other's knowledge; a concurrent write is a potential conflict that the application must resolve, rather than silently discarding one with LWW
   c) Detecting duplicate message IDs in the message queue
   d) Checking whether two write requests arrived within 100ms of each other on the network

3. Lamport clocks provide:

   a) An exact ordering that precisely reflects the real wall-clock time of each event
   b) A consistent total ordering of events that respects causality: if A → B (A happens-before B), then clock(A) < clock(B); however, the inverse is NOT guaranteed — clock(A) < clock(B) does NOT mean A → B, because A and B may be concurrent events that simply happened to get different Lamport values; Lamport clocks are simpler than vector clocks (one integer vs. one vector) but cannot detect concurrent writes
   c) A mechanism to synchronise physical clocks between processes to within 1ms
   d) A total order that guarantees the inverse: if clock(A) < clock(B), then A happened-before B

4. The "last write wins" conflict resolution strategy is problematic because:

   a) It requires all machines to run on the same NTP server
   b) With clock skew, the write with the highest timestamp is not necessarily the last causal write; two independent writes can both have "the latest" timestamp depending on which machine's clock is ahead; in the stock-deduction example, if machine B's clock is 100ms behind and B reads stock=50 and deducts 5, its timestamp appears earlier than machine A's concurrent deduction of 3; LWW keeps A's stock=47 but the correct result is 42; the customer's purchase was silently lost with no error returned
   c) LWW is incompatible with the SQL standard and cannot be implemented in relational databases
   d) LWW requires vector clocks to implement correctly

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement the Brewbase vector clock simulator as described in Lab C26-LAB02. Submit `vector_clock.py` and `test_clocks.py` with all tests passing. Include a written explanation of how the concurrent stock deduction is detected and resolved.
2. Research CRDTs (Conflict-free Replicated Data Types). What is a G-Counter CRDT? How does it merge concurrent increment operations from multiple replicas without conflict? Implement a G-Counter in Python and demonstrate that two concurrent increments (3 and 5 from different replicas) correctly produce 8 after merge.
3. Research CockroachDB's Hybrid Logical Clock implementation. How does CockroachDB use HLC to provide serialisable isolation across nodes without a global clock (like Google Spanner's TrueTime)? What is the maximum clock skew that CockroachDB tolerates before rejecting transactions, and why?

## 13. Lesson summary

Wall-clock time cannot order distributed events because clock skew (1–100ms in cloud environments) makes the same timestamp appear on two machines for events that actually happened at different times. The happens-before relation (A → B: A is the cause of B) provides a correct foundation for causality. Lamport clocks (a single counter) provide a consistent total order respecting causality but cannot detect concurrent events. Vector clocks (one counter per process) detect concurrency exactly: if neither clock ≤ the other component-wise, the events are concurrent and must be explicitly resolved. Last-write-wins is dangerous with clock skew because it silently discards causally-later writes. Hybrid Logical Clocks combine causality with physical time, used in distributed databases like CockroachDB.

## 14. Further learning

- [Lamport, L. (1978). Time, Clocks, and the Ordering of Events in a Distributed System](https://lamport.azurewebsites.net/pubs/time-clocks.pdf)
- [Designing Data-Intensive Applications — Chapter 8: The Trouble with Distributed Systems (Kleppmann)](https://dataintensive.net/)
- [Hybrid Logical Clocks — Kulkarni et al.](https://cse.buffalo.edu/tech-reports/2014-04.pdf)
- [CRDT resources — crdt.tech](https://crdt.tech/)
