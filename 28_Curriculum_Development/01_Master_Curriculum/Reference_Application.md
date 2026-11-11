# Reference Application: Brewbase

> Status: **specification only** (draft, 2026-11-11). The code is a later deliverable and will live in its own repository folder, written by us.
> Purpose: one original, realistic system that labs and projects reuse, so learners deepen their understanding of a single system instead of meeting a new toy app in every course.

## What it is

Brewbase is a small ordering system for a chain of coffee shops. Customers browse a menu and place orders; baristas see orders in a queue; stock levels update; managers see sales.

## Components

| Component | Technology | Responsibility | Port (default) |
|---|---|---|---|
| `web` | React (Vite) static front end, served by NGINX | Menu, cart, order status, barista board | 8080 |
| `orders-api` | Node.js (LTS) + Express-style HTTP API | Create/read orders, publish `order.placed` events | 3000 |
| `inventory-api` | .NET (LTS) minimal API | Stock levels, reserve stock for an order | 5000 |
| `worker` | Python 3 | Consumes `order.placed`, reserves stock, updates order status, sends notifications (log only) | – |
| `postgres` | PostgreSQL (current major) | Orders and inventory databases (separate schemas) | 5432 |
| `cache` | Valkey (Redis-compatible) | Menu cache, rate-limit counters | 6379 |
| `queue` | RabbitMQ | `orders` exchange and `order-processing` queue | 5672 / 15672 |

Every service exposes `/healthz` (liveness), `/readyz` (readiness), `/metrics` (Prometheus format) and structured JSON logs, with OpenTelemetry tracing that can be switched on.

## Request flow

1. A customer submits an order in `web` → `POST /orders` on `orders-api`.
2. `orders-api` writes the order (status `PENDING`) to PostgreSQL and publishes `order.placed` to RabbitMQ.
3. `worker` consumes the event and calls `inventory-api` `POST /reservations`.
4. On success the worker sets the order to `CONFIRMED`; on failure, to `REJECTED` with a reason.
5. `web` polls `GET /orders/{id}` (later: server-sent events) to show status.

## How courses use it

| Course | Uses |
|---|---|
| C05 Python, C06 Bash | Scripts that call its APIs, parse its logs, check its health endpoints |
| C11 CI/CD | Separate pipelines for the Node.js, .NET and React components; artifact publishing; environment promotion; blue-green and canary releases of `orders-api` |
| C12 Docker | Containerise one service, then all of them with Compose; image optimisation and hardening |
| C13 Terraform, C17-C19 clouds | Infrastructure for running it on VMs, then managed containers/Kubernetes, managed PostgreSQL |
| C15 Kubernetes | Full deployment with Helm, Gateway API, autoscaling, NetworkPolicies, GitOps |
| C21 DevSecOps | SAST/SCA/secret scanning, SBOMs and signing for its images, DAST against `web` and APIs |
| C22 SRE | SLOs for order placement; incident simulations (queue backlog, DB connection exhaustion, bad deploy) |
| C25 Observability | Metrics, logs and traces across the order flow |
| C26 Distributed Systems | Event-driven design, idempotency, retries, outbox pattern, caching, failure injection |
| C27 FinOps | Cost per order as a unit metric |

## Built-in failure switches (for troubleshooting labs)

Environment variables that make the system fail realistically, used by "break the machine" labs:
`FAIL_DB_POOL_SIZE` (tiny connection pool), `INVENTORY_LATENCY_MS`, `WORKER_CRASH_RATE`, `ORDERS_MEMORY_LEAK`, `DROP_READINESS`, `BAD_CONFIG_KEY`.

## Constraints

- Runs on a laptop with Compose in under 2 GB RAM.
- No external paid services; notifications are logged, not sent.
- Licences: our code under an open licence chosen at publication; dependencies limited to permissive licences.
