---
id: C26-L01
title: "Partial failure and the fallacies of distributed computing"
course: C26
module: C26-M1
lesson_number: 1
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

A single-process program either works or crashes. A distributed system can be simultaneously working and crashed: a request may have succeeded on the server but the response was lost; a database write may be half-committed; a dependency may be responding to some callers but not others. This partial failure is not an edge case — it is the default state of networks and machines at scale. This lesson establishes the theoretical foundation for all C26 labs: failure models, the fallacies that lead engineers to build fragile systems, and why a caller can never be certain of the outcome of a remote call.

## 2. Prerequisites

- C04-L11: HTTP and service communication fundamentals
- C12-L13: Networking basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain why partial failure makes distributed systems fundamentally harder than single-process programs
2. Classify failures using crash-stop, crash-recovery, omission, timing, and Byzantine models
3. Demonstrate that a caller cannot distinguish a slow dependency from a dead one, and explain the role of timeouts
4. Identify gray failures and the fallacies of distributed computing in a real architecture

## 4. Conceptual explanation

### The fallacies of distributed computing

Peter Deutsch (Sun Microsystems, 1994) enumerated eight assumptions developers make when building distributed systems. All eight are false:

1. **The network is reliable** — packets are dropped, routers fail, NIC firmware has bugs
2. **Latency is zero** — a cross-datacenter call adds 50–150ms; a cross-region call adds 100–300ms
3. **Bandwidth is infinite** — large payloads create back-pressure; network limits exist
4. **The network is secure** — man-in-the-middle attacks, ARP spoofing, DNS hijacking
5. **Topology doesn't change** — IPs change, services move, load balancers get replaced
6. **There is one administrator** — different teams own different components; policy conflicts exist
7. **Transport cost is zero** — serialisation, compression, TLS handshakes all have CPU cost
8. **The network is homogeneous** — microservices use different languages, protocols, encoding formats

### Failure models

| Model | Description | Example |
|---|---|---|
| **Crash-stop** | Process halts; never recovers; other processes detect absence | Kubernetes pod OOMKilled; exits immediately |
| **Crash-recovery** | Process crashes; may restart with durable state; messages in-flight lost | PostgreSQL crash; restarts with WAL recovery |
| **Omission** | Process fails to send/receive some messages; keeps running | Network interface drops 5% of packets |
| **Timing** | Process responds but too slowly; outside agreed time bounds | GC pause causes 2-second response delay |
| **Byzantine** | Process sends incorrect or malicious responses; hardest to handle | Corrupted hardware; compromised node |

Most distributed systems assume crash-recovery failure (not Byzantine). Protocols are designed to tolerate a minority of crashes, not arbitrary behavior.

### The fundamental problem: unknown outcome

Consider a client sending a request to a server:

```
Client → [request] → Server
Client ← [response] ← Server  ← this step may fail
```

If the client does not receive a response, it cannot know:
1. Did the request arrive? (maybe the network dropped it before arrival)
2. Did the server process it? (maybe the server crashed mid-process)
3. Did the server send the response? (maybe the response was lost in transit)

This unknown outcome is the root of the dual-write problem (C26-L11), idempotency design (C26-L11), and saga compensation patterns (C26-L08). A timeout only tells you that the client stopped waiting — it says nothing about the server's state.

### Gray failures

Gray failures are partial failures where a component appears up (passes health checks) but is degraded (not serving traffic correctly):

- Responds to health check pings but is too slow to handle real requests
- Accepts connections but drops 20% of them
- Responds to simple queries but times out on complex ones
- One replica healthy; two replicas degraded; load balancer sends 67% of traffic to degraded replicas

Liveness checks (is the process running?) detect crash-stop failures. Readiness checks (can the process serve traffic?) detect some gray failures. Blackbox monitoring (synthetic probes from outside) detects end-to-end gray failures.

### Latency numbers every engineer should know

| Operation | Approximate latency |
|---|---|
| L1 cache reference | 1 ns |
| Main memory reference | 100 ns |
| SSD random read | 100 µs |
| Intra-datacenter round trip | 0.5 ms |
| Cross-datacenter round trip (same region) | 5 ms |
| Cross-region round trip (EU-US) | 100 ms |
| Disk seek (HDD) | 10 ms |
| TCP retransmit | 50–1000 ms |

**Implication for timeout design:** a cross-datacenter call that normally completes in 5ms should have a timeout of 50–100ms (10–20× the normal latency). A 30-second timeout is not a timeout — it is a resource hold that lasts 30 seconds per failed request.

### The end-to-end argument

Reliability cannot be fully delegated to the network layer. A database that acknowledges a write does not guarantee the write is durable until the application layer confirms it was received and stored (not just sent over TCP). TCP guarantees delivery to the OS receive buffer, not to the application. The end-to-end principle says: correctness checks must be implemented at the application level because only the application knows whether the full operation succeeded.

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant Client
    participant Network
    participant Server

    Client->>Network: request
    Network->>Server: request (delivered)
    Server->>Server: process (commits to DB)
    Server->>Network: response
    Network--xClient: response LOST

    Note over Client: timeout fires<br/>Client cannot know:<br/>- was request received?<br/>- was DB write committed?<br/>- was response generated?
```

## 6. Real-world engineering examples

**The CloudFlare 2019 outage:** A regex CPU spike caused by a WAF rule made Cloudflare's edge servers consume 100% CPU for 27 minutes. HTTP responses returned 502. Health checks passed because the servers were still accepting TCP connections. Load balancers kept sending traffic. The failure was an omission failure — servers accepted connections but could not process them — and the standard health check model failed to detect it. Resolution required a separate end-to-end synthetic health check that actually processed a request.

**The Brewbase "did it work?" problem:** When a customer submits an order on mobile and the connection drops immediately after sending, the UI shows "unknown — check your orders list." The server may have committed the order. The client does not know. This is a partial failure of the response path. The correct UI behavior is to show "order status unknown — checking..." and re-query the server with an idempotency key to find out whether the order was created. Any system that claims "order failed" on a timeout is lying — it only knows the response was not received.

## 7. Technical demonstration

```bash
# Lab setup: Brewbase with Toxiproxy for failure injection
# (not executed — lab reference)

# Toxiproxy sits between services and injects failures:
# toxiproxy-server: maps proxy:listen-port → upstream:target-port
# toxiproxy-cli: adds toxics (latency, bandwidth, timeout, reset, etc.)

# Example: add 2000ms latency between worker and inventory-api
# toxiproxy-cli toxic add orders-proxy -t latency -a latency=2000

# Example: add a network partition (100% packet loss)
# toxiproxy-cli toxic add orders-proxy -t bandwidth -a rate=0

# Example: add TCP reset (simulates crashed server)
# toxiproxy-cli toxic add orders-proxy -t reset_peer -a timeout=100

# While Toxiproxy injects failures, check what each component believes:
# SELECT status FROM orders WHERE id = :id  (from each service's DB view)
# Compare with what the customer's client shows
```

## 8. Hands-on lab

**Lab C26-LAB01: Who knows what? Partition Brewbase with Toxiproxy**

Setup: Run Brewbase with Toxiproxy in the Docker Compose environment.

1. Start Brewbase with Toxiproxy proxying connections between: worker → inventory-api, orders-api → PostgreSQL, and worker → PostgreSQL.
2. Submit 10 orders under normal conditions. Verify all complete.
3. Inject 2-second latency between orders-api and PostgreSQL. Submit 5 more orders. Record: (a) what the orders-api responded to the client, (b) what the database contains, (c) what the worker believes.
4. Inject a network partition (packet loss = 100%) between worker and inventory-api for 30 seconds. Submit 5 orders. After the partition resolves, record: (a) what inventory-api shows (stock levels), (b) what orders-api shows (order status), (c) what the customer would see.
5. Inject a TCP reset between orders-api and PostgreSQL. Submit 5 orders. Record: (a) what error orders-api received, (b) what the database contains (were the rows inserted?), (c) can a re-submit create duplicates?
6. Write a 1-page report: for each injection, map the failure model (which category from section 4), describe the unknown outcome, and identify which part of the system is the source of truth for the order's true state.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using wall-clock time for ordering events across services | Clock skew causes incorrect ordering; "last write wins" loses real updates | Use logical clocks or vector timestamps (C26-L02) |
| Setting timeouts that are longer than the user's patience | Users retry manually while the original request is still in-flight; duplicates | Set timeouts at 2–3× p99 latency; implement idempotency keys |
| Treating TCP connection as confirmation of delivery | TCP only confirms delivery to the OS buffer; not to the application | Implement application-level acknowledgements |
| Health checks that only test process liveness, not request processing | Gray failures are invisible; load balancer sends traffic to degraded instances | Add readiness probes that make a lightweight real request |
| Catching all exceptions and returning 200 OK | Callers believe the request succeeded when it failed | Only return 200 for confirmed successes; return 500/503 for failures; never swallow exceptions silently |

## 10. Best practices

1. **Design for the unknown outcome** — any remote call can fail in the middle; always design what happens if the caller never receives a response (idempotent retry, status check endpoint).
2. **Set timeouts everywhere** — a missing timeout is a resource leak; connections, threads, and database locks are held until the OS default timeout (which may be minutes).
3. **Implement end-to-end health checks** — synthetic probes that complete a full request path detect gray failures that liveness-only health checks miss.
4. **Never silently swallow exceptions** — log every failure at minimum; propagate or transform errors into appropriate HTTP status codes so callers can distinguish success from failure.
5. **Document the failure domain of every integration** — for each external call, write down: what failure mode is expected (crash-stop, timing), what the caller should do on timeout, and what state may be uncertain.

## 11. Knowledge check

1. A client sends a database write request and receives a timeout. What can the client conclude?

   a) The write definitely failed; it is safe to retry without risk of duplication
   b) The client cannot determine whether the write was committed — the request may have been received and committed (response lost), partially processed (crash during processing), or never received (network drop before arrival); the timeout only means the client stopped waiting; the correct response is to implement an idempotency key and query the server for the write's status before retrying; retrying without an idempotency key may create a duplicate
   c) The write definitely succeeded; the response was lost in transit
   d) The write was definitely rejected; the database was unavailable

2. The "gray failure" problem refers to:

   a) A failure model where only a minority of requests fail, making detection difficult since most traffic succeeds
   b) A failure mode where a component passes health checks (is liveness-healthy) but cannot correctly serve real requests — examples: a Java service that passes TCP health checks during a Stop-The-World GC pause, a service that handles simple requests but times out on complex queries, or a replica that is running but lagged too far behind to serve consistent reads; standard liveness checks do not detect gray failures because they only verify that the process is running and accepting connections
   c) A failure type specific to Byzantine systems where responses are maliciously incorrect
   d) A degraded network state where only high-priority packets are dropped

3. The end-to-end argument states that:

   a) All reliability guarantees must be implemented in the network layer (TCP/IP)
   b) Reliability guarantees implemented only at intermediate layers (network, transport) are insufficient; the application must implement its own correctness checks because only the application can know whether the full end-to-end operation succeeded; TCP guarantees delivery to the OS receive buffer but not to the application; a database that acknowledges a write to the network layer has not guaranteed the write is durable until the application confirms persistence; without application-level acknowledgement, failures at any layer after TCP delivery can silently corrupt correctness
   c) Every API call must include a checksum of the request and response payload
   d) Service meshes must implement mTLS to satisfy the end-to-end reliability requirement

4. The fallacy "the network is reliable" leads engineers to:

   a) Design systems that can only handle one request at a time to prevent network congestion
   b) Build systems that assume remote calls always succeed and therefore omit retry logic, timeout configuration, and error handling for network failures; when the network does fail (packet loss, NIC firmware bug, switch restart), these systems either hang indefinitely waiting for a response that will never arrive, or fail with unhandled exceptions; the safeguard is to treat every remote call as potentially failing and to design the caller's behaviour on failure before writing the happy path
   c) Over-provision network bandwidth to prevent saturation
   d) Use UDP instead of TCP for all inter-service communication

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Survey the Brewbase architecture (review the C04 or C15 service diagrams). For each synchronous inter-service call, classify: (a) which failure model is most likely, (b) what the caller currently does on timeout, (c) what the unknown outcome state is (what might be true or false about the system state after a timeout). Document your findings in a table.
2. Research TCP's keepalive mechanism. What is the default keepalive timeout on Linux? Why does the default not protect against gray failures in most microservice environments? What application-level mechanism does gRPC use to detect dead connections that TCP keepalive does not?
3. Research the CAP theorem (preview of C26-L03). In the presence of a network partition, a distributed system can be either consistent or available, but not both. For Brewbase's order placement (a customer places an order that must deduct inventory), which is more acceptable during a partition: returning an error (consistent) or accepting the order and potentially over-selling inventory (available)? Justify your answer with business context.

## 13. Lesson summary

Distributed systems fail partially — components can be simultaneously running and broken. The eight fallacies of distributed computing enumerate the false assumptions that lead to fragile system designs: reliable network, zero latency, infinite bandwidth, secure network, stable topology, single administrator, free transport, and homogeneous network. Five failure models classify how processes fail: crash-stop (halt and never recover), crash-recovery (crash and restart with durable state), omission (drop messages while running), timing (respond too slowly), and Byzantine (respond incorrectly). The fundamental problem is the unknown outcome: a caller that receives a timeout cannot determine whether the request succeeded, failed, or is still in progress. Gray failures (service passes health checks but cannot serve requests) are undetectable by liveness checks alone. The end-to-end argument mandates application-level correctness checks.

## 14. Further learning

- [The Fallacies of Distributed Computing explained — Arnon Rotem-Gal-Oz](https://arnon.me/wp-content/uploads/Files/fallacies.pdf)
- [Designing Data-Intensive Applications — Chapter 8 (Kleppmann)](https://dataintensive.net/)
- [Gray Failure: The Achilles Heel of Cloud-Scale Systems (Microsoft Research)](https://www.microsoft.com/en-us/research/publication/gray-failure-achilles-heel-cloud-scale-systems/)
- [Toxiproxy documentation](https://github.com/Shopify/toxiproxy)
