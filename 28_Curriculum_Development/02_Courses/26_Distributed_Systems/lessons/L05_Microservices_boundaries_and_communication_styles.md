---
id: C26-L05
title: "Microservices, boundaries and communication styles"
course: C26
module: C26-M2
lesson_number: 5
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

Microservices are not an end goal — they are a tradeoff. Each independent service adds deployment overhead, network latency, operational complexity, and distributed systems problems (consistency, partial failure). The benefit is independent deployability and scalability. This lesson teaches how to identify correct service boundaries (where splitting is worth it) and where the "microservices" label disguises a distributed monolith: a system with all the disadvantages of both and the benefits of neither.

## 2. Prerequisites

- C26-L01: Partial failure and the fallacies of distributed computing

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare monoliths, modular monoliths, and microservices by team, deployment, and failure characteristics
2. Identify service boundaries using bounded contexts and data ownership
3. Choose between synchronous (REST, gRPC) and asynchronous communication for a given interaction
4. Detect distributed-monolith coupling in a dependency graph built from traces

## 4. Conceptual explanation

### Monolith vs modular monolith vs microservices

| Dimension | Monolith | Modular monolith | Microservices |
|---|---|---|---|
| **Deployment** | One deployable unit | One deployable unit | Many independent deployments |
| **Scaling** | Scale the whole thing | Scale the whole thing | Scale services independently |
| **Team structure** | One team (or unstructured) | Teams own modules | Teams own services |
| **Failure isolation** | A bug crashes the whole process | A bug may crash the whole process | A bug in one service does not crash others |
| **Network calls** | In-process (< 1µs) | In-process | Across network (1–50ms) |
| **Data consistency** | ACID transactions within one DB | ACID transactions within one DB | Distributed transactions required |
| **Observability** | Simple: one log stream, one trace | Simple | Complex: distributed tracing required |

**The modular monolith:** A well-structured monolith with enforced module boundaries (clear interfaces, no reaching into other modules' internals) provides most of microservices' team-structure benefits without the operational complexity. It is a valid long-term choice for many organisations.

**When microservices make sense:**
- Independent scaling is critical (payments service needs 100× more throughput at month-end)
- Independent deployment is critical (10 teams need to deploy without coordination)
- Different languages or runtimes are required (ML service in Python, payment service in Java)
- Failure isolation is required (a recommendation engine failure must not affect checkout)

**When microservices create problems (distributed monolith):**
- Services call each other synchronously for every request (chatty calls)
- Services share a database (data ownership violated)
- Deployments are coordinated ("service A cannot be deployed without service B")
- A change to one service requires changes to 5 others (tight coupling)

### Bounded contexts and data ownership

A bounded context (DDD, Eric Evans) is a domain area where a consistent domain model applies. The bounded context boundary is the natural microservice boundary:

```
Brewbase bounded contexts:

Ordering context → owns: orders, order_items, order_status
Inventory context → owns: products, stock_levels, reservations
Payment context → owns: payments, refunds, payment_methods
Customer context → owns: customers, addresses, preferences
Menu context → owns: menu_items, prices, categories
```

The database-per-service pattern enforces data ownership: each service has its own database schema that no other service can access directly. Cross-context data needs → use events or API calls, not direct DB joins.

**Violation example:** If orders-api and inventory-api share a database and use a JOIN to check stock during order placement, they are coupled — both must be deployed together, and either's schema change breaks the other.

### Communication styles

| Style | Protocols | When to use | Tradeoffs |
|---|---|---|---|
| **Synchronous REST** | HTTP/1.1, HTTP/2 | Query: "is this item in stock?", Command with immediate response needed | Tight temporal coupling; caller blocks |
| **Synchronous gRPC** | HTTP/2, Protobuf | High-throughput internal service calls; streaming | Binary encoding; schema evolution via proto field numbering |
| **Async messaging** | AMQP (RabbitMQ), Kafka | Work that can proceed independently; high fanout | Eventual consistency; harder to debug |
| **Async request/reply** | Correlation IDs on queue | Async semantics with response needed | Complex; correlation ID management |

**Choosing synchronous vs asynchronous:**
```
Synchronous: "Can I place this order?" (need an answer before proceeding)
Asynchronous: "Process this order" (don't need to wait for inventory check to complete immediately)

Question to ask: "Does the caller need the result to continue?"
  → Yes: synchronous (or async request-reply if latency is not critical)
  → No: async messaging
```

### API versioning and backward compatibility

**URL versioning:** `/api/v2/orders` — explicit, easy to route; requires maintaining multiple versions

**Header versioning:** `Accept: application/vnd.brewbase.v2+json` — cleaner URLs; harder to test in browser

**Field addition (backward compatible):** Add optional fields — existing clients ignore them

**Field removal (breaking change):** Provide deprecation warnings for N months before removal

**gRPC protobuf:** Field numbers are permanent; never re-use a field number; use `reserved` keyword for removed fields

### Distributed monolith anti-patterns

```python
# Anti-pattern: synchronous call chain (N+1 problem for distributed systems)
# orders-api calls inventory-api synchronously
# inventory-api calls payment-api synchronously
# payment-api calls fraud-api synchronously
# Total latency = sum of all service latencies
# Failure of any one = failure of the whole request

# Detection: build a service dependency graph from distributed traces
# Any service with > 3 synchronous downstream dependencies is likely a bottleneck

# Fix patterns:
# 1. Async: publish an event instead of a synchronous call
# 2. Data denormalization: cache needed data locally (eventual consistency)
# 3. Merge services: if two services always call each other, they may belong together
```

## 5. Architecture and working principles

```mermaid
graph TD
    CLIENT["Mobile App"]
    OA["orders-api\n(Ordering context)"]
    IA["inventory-api\n(Inventory context)"]
    PA["payments-api\n(Payment context)"]
    MQ["RabbitMQ\n(async events)"]

    CLIENT -->|"POST /orders (sync)"| OA
    OA -->|"reserve_stock (sync)"| IA
    OA -->|"charge_payment (sync)"| PA
    OA -->|"order.created (async event)"| MQ
    MQ -->|"notify kitchen\nnotify loyalty\nupdate analytics"| MQ

    style OA fill:#1565c0,color:#fff
    style IA fill:#1b5e20,color:#fff
    style PA fill:#4a148c,color:#fff
```

## 6. Real-world engineering examples

**The Shopify modular monolith:** Shopify ran on a Ruby on Rails monolith for 15 years. Rather than rewrite as microservices, they invested in modular monolith architecture — strict module boundaries, no reaching across modules, enforced by CI lint rules. When they needed to scale specific workloads, they extracted those modules into separate services. This avoided the operational complexity of microservices while enabling targeted extraction where it mattered. The key lesson: modular monolith first, extract when you have clear evidence of the need.

**The Brewbase distributed monolith detection:** A startup deployed "microservices" for Brewbase: 12 services, all calling each other synchronously. Distributed traces showed that placing a single order required synchronous calls to 7 services, with a p99 latency of 4.2 seconds. The trace also showed that 3 of the 12 services always deployed together (they shared a table). The service dependency graph revealed that the system was a distributed monolith: all the complexity of distributed systems plus none of the independence benefits. The resolution was to collapse the 3 co-deployed services into one and convert 4 synchronous cross-service calls to async events, reducing order placement p99 to 180ms.

## 7. Technical demonstration

```python
# Generating a service dependency graph from traces
# (using Jaeger or Tempo trace data)

# A Python script that queries Tempo for all traces in a 1-hour window
# and builds a dependency graph from span parent/child relationships

import requests
import json
from collections import defaultdict

def get_service_graph(tempo_url, start_ns, end_ns):
    """Query Tempo for traces and build a service dependency graph."""
    # Query Tempo search API
    # resp = requests.get(f"{tempo_url}/api/search",
    #     params={"start": start_ns, "end": end_ns, "limit": 1000})
    # traces = resp.json()["traces"]

    # For each trace, fetch spans and extract service→service calls
    edges = defaultdict(lambda: defaultdict(int))
    # for trace in traces:
    #     trace_detail = requests.get(f"{tempo_url}/api/traces/{trace['traceID']}")
    #     spans = trace_detail.json()["resourceSpans"]
    #     for span in spans:
    #         service = span["resource"]["attributes"]["service.name"]
    #         for child_span in span.get("children", []):
    #             child_service = child_span["resource"]["attributes"]["service.name"]
    #             edges[service][child_service] += 1
    return edges

# Output: a Mermaid or graphviz diagram showing which service calls which
# Identify: circular dependencies, services with > 5 downstream calls,
# services that always appear together in traces (candidates for merging)
```

## 8. Hands-on lab

**Lab C26-LAB05: Map Brewbase's real dependencies**

Prerequisite: C25 observability stack running and collecting traces from Brewbase.

1. Run Brewbase with the full observability stack (Tempo). Generate load: 200 orders across 10 minutes.
2. Using Tempo's service graph feature (or the Python script above), generate a service dependency graph. Display it in Grafana's service graph panel.
3. Compare the actual dependency graph to the intended architecture diagram (provided in the lab). Identify: (a) any services that call each other bidirectionally (circular dependency), (b) any services that always appear in the same trace together (candidates for merging), (c) the longest synchronous call chain.
4. Find two specific coupling issues: (a) a shared table access (look for the same DB host in traces from different services), (b) a synchronous call that could be an async event (look for "fire and forget" calls where the caller does not use the response).
5. Write a 1-page boundary proposal: for each identified coupling, propose either (a) merging the services, (b) converting the call to an async event, or (c) introducing an anti-corruption layer. Justify each choice.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Services sharing a database table | Schema change in one service breaks the other; impossible to deploy independently | Enforce database-per-service; use API or events for cross-service data access |
| Synchronous call chain > 3 services deep | p99 latency = sum of all service latencies; one slow service degrades all callers | Break chains with async events; cache denormalized data locally |
| "Microservices" with lock-step deployment | Zero deployment independence; all disadvantages of both monolith and microservices | Either merge tightly-coupled services into one or remove the coupling |
| gRPC without protobuf field number discipline | Breaking changes when fields are removed or renumbered | Mark removed fields as `reserved`; never reuse field numbers |
| REST versioning via URL with no deprecation timeline | Old versions accumulate forever; impossible to remove them | Publish deprecation dates at version release; remove after 6+ months |

## 10. Best practices

1. **Start with a modular monolith** — extract services when you have specific evidence for the need (independent scaling, independent deployment, language mismatch); don't split preemptively.
2. **Service boundary = data ownership boundary** — a service owns a table if it is the only service that writes to it; reading is acceptable via API, never via shared DB.
3. **Use async messaging for one-way notifications** — if the caller does not need a response to proceed, use async; each additional synchronous call adds to the critical path latency.
4. **Build service dependency graphs from traces** — running services contradict design diagrams; traces show actual communication; run a dependency audit quarterly.
5. **Choose backward-compatible API evolution** — add optional fields freely; never remove or rename fields without a deprecation period; use protobuf field numbers religiously.

## 11. Knowledge check

1. A "distributed monolith" describes a system where:

   a) All services run on a single physical machine to reduce network latency
   b) Services are deployed as separate processes (and thus appear to be microservices) but are so tightly coupled — through shared databases, synchronous call chains, or lock-step deployments — that they cannot be deployed, scaled, or failed independently; this combines the disadvantages of both architectures: the operational complexity of distributed systems (network failures, consistency issues, distributed tracing needed) with no deployment independence benefit; detecting a distributed monolith requires a service dependency graph built from traces, not from design documentation
   c) A monolith that is replicated across multiple datacenters for high availability
   d) A microservices architecture where all services use a shared RPC framework

2. The bounded context concept from DDD is used for service boundary identification because:

   a) DDD is a legal requirement for GDPR-compliant microservice architectures
   b) A bounded context defines a domain area with a consistent model and clear ownership; the boundary of a bounded context is the natural microservice boundary because within the context, models are consistent (no impedance mismatch), and outside the boundary, only the published interface (events or API) is used; this means a service can be changed internally without affecting other services, as long as its published interface is backward-compatible; the database ownership follows naturally: the service owns the tables in its bounded context
   c) Domain-driven design automatically generates service interfaces from entity definitions
   d) Bounded contexts provide cryptographic isolation between services at the network level

3. Asynchronous messaging is preferred over synchronous REST for:

   a) Any inter-service communication because it always has lower latency
   b) Work that can proceed independently of the caller's current execution — if service A places an order and service B needs to send a confirmation email, A does not need to wait for the email to be sent before returning success to the customer; publishing an `order.created` event and returning immediately reduces A's response time by the duration of B's email sending; async is preferred when the caller does not need the result to continue, when fan-out to many consumers is needed (one event, N listeners), and when the work is retriable without blocking the user
   c) All database writes because databases are inherently asynchronous
   d) Any call that must be idempotent, since async messaging automatically provides idempotency

4. The main operational advantage of gRPC over REST for internal service communication is:

   a) gRPC automatically load-balances across service instances using consistent hashing
   b) gRPC uses HTTP/2 for multiplexing (many requests on one connection without head-of-line blocking), binary Protobuf encoding (smaller payloads, faster serialisation than JSON), schema enforcement via `.proto` files (compile-time type checking), and native bi-directional streaming; for internal service communication at high throughput (millions of calls/second), gRPC reduces CPU for serialisation and reduces connection overhead; the tradeoff is that Protobuf is binary (harder to debug than JSON) and requires a schema file shared between client and server
   c) gRPC automatically handles network partitions and retries without application code
   d) gRPC uses UDP for lower latency than TCP-based REST

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the Lab C26-LAB05 service graph, draw the before-and-after architecture for Brewbase: (before) the distributed monolith as it exists; (after) a proposed architecture with the coupling removed. For each change, write one ADR (see C25-L23 format).
2. Research the strangler fig pattern for microservices extraction. How does it allow incremental extraction from a monolith without a big-bang rewrite? Apply it to Brewbase: if you were extracting the payments service from a monolith, what would the strangler fig migration look like? What is the routing mechanism during the transition?
3. Research service mesh vs. application-level resilience. For synchronous service calls in Brewbase, some resilience patterns (timeouts, retries, circuit breakers) can be implemented in the service mesh (Istio/Linkerd) instead of in application code. What are the advantages (language-agnostic, centralised policy)? What are the disadvantages (application code doesn't know about retries; retry amplification can still occur)? For Brewbase, what is the right split of responsibility between mesh and application?

## 13. Lesson summary

The monolith-to-microservices spectrum has three points: monolith (one deployable), modular monolith (one deployable with enforced module boundaries), and microservices (many deployables). The modular monolith is a valid long-term architecture — extract services only when there is a specific demonstrated need (independent scaling, independent deployment, language mismatch). Service boundaries follow bounded contexts and data ownership: a service owns a set of tables that no other service writes directly. Synchronous calls couple callers temporally (caller blocks) and should be replaced with async events wherever the caller does not need the response. Distributed monolith detection requires building a service dependency graph from distributed traces — not from design diagrams.

## 14. Further learning

- [Domain-Driven Design — Eric Evans (book)](https://www.domainlanguage.com/ddd/)
- [Building Microservices — Sam Newman (book)](https://samnewman.io/books/building_microservices/)
- [The Modular Monolith — Shopify Engineering](https://shopify.engineering/deconstructing-monolith-designing-software-maximizes-developer-productivity)
- [Microservices — Martin Fowler](https://martinfowler.com/articles/microservices.html)
