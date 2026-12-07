# 18 - Distributed Systems & Advanced Engineering

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Senior SRE, platform and cloud roles require reasoning about distributed systems: replication, consistency, consensus, partitioning, caching, queues and service meshes - and applying them in system-design interviews and real architecture decisions.

## Important concepts

- Scalability: vertical vs horizontal; stateless services
- Replication, partitioning/sharding, consistency models, CAP/PACELC
- Consensus (Raft) and coordination (etcd, ZooKeeper)
- Caching strategies (Redis), CDNs
- Message queues and event streaming (RabbitMQ, Kafka)
- Microservices patterns: API gateway, saga, CQRS, circuit breaker
- Service mesh (Istio, Linkerd): mTLS, retries, traffic shifting
- Databases: SQL vs NoSQL, indexes, transactions, backups
- Timeouts, retries with jitter, backpressure and load shedding

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M18-012 | [PostgreSQL documentation](https://www.postgresql.org/docs/current/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Authoritative docs for the most popular open-source relational database; its tutorial is an excellent SQL primer |
| M18-013 | [MongoDB University (free courses)](https://learn.mongodb.com/) | Course / Structured Programme | Beginner-Intermediate | Combined | Free (registration required) | Stage 3-4 | Free official courses with labs; covers NoSQL concepts that complement relational knowledge |
| M18-009 | [Redis documentation](https://redis.io/docs/latest/) | Official Documentation | Intermediate | Combined | Free | Stage 4-5 | The default caching layer in most web architectures; caching strategies are a common design topic |
| M18-008 | [RabbitMQ tutorials and documentation](https://www.rabbitmq.com/tutorials) | Tutorial / Guide | Intermediate | Practical | Free | Stage 4-5 | Official tutorials in many languages for one of the most widely deployed message brokers |
| M18-002 | [Distributed Systems lecture notes (Martin Kleppmann, University of Cambridge)](https://www.cl.cam.ac.uk/teaching/2122/ConcDisSys/dist-sys-notes.pdf) | Book | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Free, accessible lecture notes from the author of Designing Data-Intensive Applications (lecture videos also free) |
| M18-006 | [Microservice Architecture patterns (microservices.io)](https://microservices.io/patterns/) | Reference / Tool | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Comprehensive free pattern language for microservices, frequently referenced in design discussions |
| M18-007 | [Apache Kafka documentation](https://kafka.apache.org/documentation/) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 4-6 | Kafka is the most common event-streaming platform in job descriptions at product companies |
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | GitHub Repository / Project | Intermediate-Advanced | Theoretical | Free | Stage 5-7 | One of the most-starred learning repositories on GitHub; the standard free system-design interview resource |
| M18-011 | [Linkerd documentation](https://linkerd.io/docs/overview/) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 5-6 | Simpler mesh that is quick to learn; good for understanding mesh concepts |
| M18-003 | [Dynamo: Amazon's Highly Available Key-value Store (SOSP 2007)](https://www.allthingsdistributed.com/files/amazon-dynamo-sosp2007.pdf) | Research Paper / Whitepaper | Advanced | Theoretical | Free | Stage 5-6 | One of the most influential industry papers; its ideas live on in Cassandra, Riak and DynamoDB |
| M18-004 | [The Raft Consensus Algorithm (paper, visualisation and resources)](https://raft.github.io/) | Research Paper / Whitepaper | Advanced | Theoretical | Free | Stage 5-6 | Understandable consensus algorithm behind etcd (Kubernetes' datastore), Consul and many databases |
| M18-001 | [MIT 6.5840 (formerly 6.824): Distributed Systems](https://pdos.csail.mit.edu/6.824/) | Course / Structured Programme | Advanced | Combined | Free | Stage 5-6 | The definitive free distributed-systems course with rigorous labs; lectures, notes and papers are public |
| M18-010 | [Istio documentation](https://istio.io/latest/docs/) | Official Documentation | Advanced | Combined | Free | Stage 5-6 | The most widely used service mesh; frequently requested for senior platform/SRE roles |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M11-004 | [Azure Architecture Center (incl. Cloud Design Patterns)](https://learn.microsoft.com/en-us/azure/architecture/) | Official Documentation | Intermediate-Advanced | Free |
| M12-003 | [Google Cloud Architecture Center (incl. Well-Architected Framework)](https://docs.cloud.google.com/architecture) | Official Documentation | Intermediate-Advanced | Free |
| M24-001 | [Netflix TechBlog](https://netflixtechblog.com/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M24-012 | [Uber Engineering Blog](https://www.uber.com/blog/engineering/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M10-005 | [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) | Research Paper / Whitepaper | Advanced | Free |
| M14-011 | [Dapper, a Large-Scale Distributed Systems Tracing Infrastructure](https://research.google/pubs/dapper-a-large-scale-distributed-systems-tracing-infrastructure/) | Research Paper / Whitepaper | Advanced | Free |

**Coverage:** 11 theoretical · 1 practical · 7 combined; 7 official docs/standards; 6 with hands-on practice.

## Practical exercises

1. Implement MIT 6.5840 Lab 1 (MapReduce) and Lab 2 (Raft)
2. Add Redis caching to an API and measure latency and hit ratio
3. Build a producer/consumer with Kafka or RabbitMQ and test at-least-once delivery
4. Enable Istio mTLS and a 90/10 traffic split between two versions
5. Write up two system-design problems from the System Design Primer

## Related projects

- **A7 - Highly available distributed application** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a7)

## Career relevance

Core for senior SRE and Platform roles and for FAANG/product-company system-design rounds; optional for entry-level DevOps.

## Core vs optional

Mandatory for senior roles: system-design fundamentals, caching, queues, databases. Optional/specialisation: consensus internals, service mesh.

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **HashiCorp products (Terraform, Vault, Consul, Nomad, Packer, Vagrant) licensing; OpenTofu; IBM acquisition** (Licence change, Releases after 2023-08-10 under BSL; IBM ownership from 2025-02-27): HCL skills transfer to both Terraform (BSL, free for most end users) and OpenTofu (MPL 2.0, CNCF; CLI is tofu). Check employer policy.
- **Redis licensing / Valkey fork** (Licence change, Redis 7.4 (2024); AGPLv3 option from Redis 8.0 (2025-05-01)): For learning, either Redis 8 (AGPLv3 option) or Valkey (BSD) works; check which one your distro or cloud provider ships.
- **Elasticsearch / Kibana licensing** (Licence change, 2024 (rolled out in the weeks after the announcement)): Elasticsearch (AGPL/SSPL/ELv2) and OpenSearch (Apache 2.0) are both valid learning targets.
- **HashiCorp Vault licence / OpenBao fork** (Licence change, 2023-12 fork; 2025-06-17 OpenSSF sandbox): Vault concepts and API largely map to OpenBao (bao CLI); choose per employer policy.
