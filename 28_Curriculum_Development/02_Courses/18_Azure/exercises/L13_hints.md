---
lesson: C18-L13
type: hints
---

# L13 Hints — Azure Cache for Redis and Azure Service Bus

**Q1 hint:** Look at which tiers support replication, VNet injection, and clustering. Which tier requires VNet injection vs. which supports private endpoints?

**Q2 hint:** Think about the three phases of a Redis miss: was the key written? Did it expire? Was it evicted? Each is a different root cause.

**Q3 hint:** How many receivers can consume a single message in a queue vs. a topic subscription?

**Q4 hint:** "At-least-once" means the same message can arrive more than once. What happens to a Brewbase order if the same message is processed twice without idempotency?
