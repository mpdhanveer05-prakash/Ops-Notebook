---
lesson: C18-L13
type: answers
---

# L13 Answers — Azure Cache for Redis and Azure Service Bus

**Q1.** What is the difference between Azure Cache for Redis Basic, Standard, and Premium tiers?

Basic is a single-node cache with no SLA, intended for development. Standard adds a replicated secondary node and Microsoft SLA. Premium adds clustering, geo-replication, VNet injection, and persistence. Brewbase uses Standard C2 for the orders session cache because VNet injection is not required at that tier; a Premium P1 is used where VNet integration is mandatory.

**Q2.** A Brewbase service reads a session key from Redis and receives `null`. List three reasons this can happen.

1. The key was never written (the session was not cached before this read).
2. The key's TTL expired and Redis evicted it.
3. The Redis eviction policy (e.g., `allkeys-lru`) evicted the key under memory pressure.

**Q3.** What is the difference between Service Bus queues and topics?

A queue is a point-to-point channel: one message is received by exactly one consumer. A topic supports publish-subscribe: one message can be delivered to multiple subscriptions, each with its own filter and receiver. Brewbase uses a queue for order processing commands (one processor per order) and a topic for order-status events (notification service and analytics service both subscribe).

**Q4.** Why must the Brewbase worker's Service Bus consumer be idempotent?

Service Bus delivers messages with at-least-once semantics. If the consumer crashes after processing but before completing the lock, the message becomes visible again and is redelivered. An idempotent consumer produces the same outcome whether it processes the message once or multiple times, preventing duplicate orders or double charges.
