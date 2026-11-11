# C26 Distributed Systems and Production Engineering: Prerequisites

> Draft, 2026-11-11. Lesson IDs from other courses will be linked when those syllabuses are final; C25 and C22 IDs are from their draft syllabuses.

## Required knowledge

| You need to be able to... | Why | Where it is taught |
|---|---|---|
| Explain TCP connections, timeouts, DNS resolution, HTTP and load balancing | Failure behaviour is mostly network behaviour | C04 Networking |
| Write Python programs with functions, classes, exceptions, HTTP clients and simple tests | Simulations, consumers, outbox relay, estimation worksheets | C05 Python |
| Build images and run multi-service environments with Compose | Modules 1-4 labs | C12 Docker |
| Deploy with Helm on kind; use Services, Gateway API routes, probes, PodDisruptionBudgets | Gateway, database, mesh, HA and scaling labs | C15 Kubernetes |
| Explain what a database transaction and an index are, and write basic SQL | Replication, outbox and partitioning labs | C01 (data basics), PostgreSQL docs |

## Recommended knowledge

| Helpful knowledge | Used in | Where it is taught |
|---|---|---|
| PromQL and Grafana dashboards | Measuring lab results in almost every lesson | C25-L04, C25-L07 |
| Reading traces and service graphs | L05 dependency mapping, L07 retry storm | C25-L15 |
| SLOs and load testing with k6 | L17 scaling, L18 operations, L21 design | C22-L03, C22-L15 |
| Go | Reading etcd, Kubernetes or Kafka client code (optional stretch goals) | C08 Go |
| TLS and certificates | Mesh mTLS lessons | C04 Networking, C21 DevSecOps |

## Self-assessment (10 questions)

1. A client sends a request and its connection times out. Name two different states the server-side operation might be in.
2. What is the difference between TCP connection timeout and read timeout?
3. In Python, how would you retry a function up to three times, waiting longer each time?
4. What does a database transaction's atomicity guarantee?
5. What does `docker compose up --scale worker=3` do, and what must be true of the worker for this to be safe?
6. A Kubernetes Deployment has 3 replicas. What happens to them during `kubectl drain` of one node if there is no PodDisruptionBudget?
7. What does an HTTP 429 response mean?
8. Two services each have 99.9% availability and one calls the other synchronously. Roughly what is the best availability of the pair?
9. Why is a hash of a user ID often used to choose a shard or a partition?
10. What is the difference between a message queue and a database table that other services poll?

### Answer key

1. Any of: never received; received but failed; succeeded but the response was lost; still running. The client cannot tell which.
2. Connection timeout limits how long to wait for the TCP handshake; read timeout limits how long to wait for data on an established connection.
3. A loop (or a library such as tenacity) catching the exception, sleeping with an increasing delay (for example 1, 2, 4 seconds) and re-raising after the last attempt.
4. Either all of the transaction's changes are applied or none are.
5. Starts three worker containers; the worker must be safe to run concurrently (no shared local state, safe competing consumption).
6. The pod on that node is evicted and rescheduled; with no PDB nothing stops other disruptions happening at the same time.
7. Too Many Requests: the client is being rate limited.
8. About 99.8% (0.999 × 0.999).
9. It spreads keys evenly and always maps the same key to the same place.
10. A queue delivers messages to consumers and tracks acknowledgement; polling a table needs the consumers to manage claiming, ordering and deletion themselves.

**Scoring:** if you got **fewer than 7** right, review first: C04 for 1, 2 and 7; C05 for 3; C12 for 5; C15 for 6; data basics (C01) for 4 and 10. Questions 8 and 9 preview this course and C22.

## Hardware, software and accounts

- **Hardware:** 16 GB RAM recommended; 8 GB is enough for the Compose labs in modules 1-4 and 7 if other stacks are stopped. 40 GB free disk.
- **Software:** Docker with Compose v2, kind, kubectl, Helm, Python 3 with pip/venv, Git. Toxiproxy, Kafka, RabbitMQ, Valkey, PostgreSQL, etcd, Envoy Gateway, Istio, Linkerd and KEDA are pulled as containers or installed during labs.
- **Accounts:** none required. Linkerd edge releases need no account.

## Skip guidance for experienced learners

| If you already... | You can test out of | How to prove it |
|---|---|---|
| Know replication, consistency models and Raft well (for example from DDIA or MIT 6.5840) | L02-L04 (keep L01) | Answer the L03 and L04 knowledge checks at 80% or better |
| Operate RabbitMQ or Kafka in production | L09 or L10 (keep L11) | Pass C26-SV2 |
| Have implemented outbox/idempotency patterns | L11 | Pass C26-SV1 |
| Run Istio or Linkerd in production | L14 (keep L15's decision exercise) | Pass C26-SV3 |
| Regularly pass system design interviews | L19-L20 (keep L21) | Pass C26-SV4 |

Everyone should do L07 (resilience patterns) and L21 (national-scale design review): they combine the rest of the course and are where most experienced engineers still find gaps.
