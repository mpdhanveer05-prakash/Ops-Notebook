# C11-LAB05 Integration and end-to-end tests in the pipeline

> Lesson: [C11-L05 Test automation strategy in pipelines](../../lessons/L05_Test_Automation_Strategy_In_Pipelines.md) · Tier: `saas-free` · Cost: free on a public repository · About 120 minutes · Status: draft, Compose, Playwright and hosted parts not yet run (see lab.yaml)

## Objective

Add a job that starts the stand-in Brewbase system (`orders-api`, `inventory-api`, `worker`, PostgreSQL, RabbitMQ, `web`) with Compose, runs API integration tests, a consumer contract check and a Playwright order-placement smoke test, uploads traces on failure, and tears the environment down in an `always()` step. Success: the job passes on `main`, fails with a readable message when `DROP_READINESS` is set, and tears the environment down.

## Environment and cost

Free GitHub account and a public repository. Locally: Node.js 22 or newer, Python 3 with PyYAML, and for the containerised run Docker Engine with Compose v2. Playwright downloads a Chromium build on first use.

## Prerequisites

C11-L04 and sections 1 to 7 of C11-L05; C12-L14 (Compose).

## Tools and versions

`docker compose version`, `node -v`. Images: `postgres:17`, `rabbitmq:4`, `nginx:stable-alpine`, `node:24-slim` and `python:3.13-slim` (through the stand-in Dockerfiles). Playwright `@playwright/test` major 1 (your `npm install` writes the exact version to the lock file; commit it).

## What you will build

```text
~/c11-lab05/brewbase/
  compose.yaml            six services with health checks
  orders-api/  inventory-api/  worker/  web/     stand-ins (Node.js, Python, Python, static page + nginx)
  tests/api/               API integration tests          tests/contract_check.js + contracts/
  e2e/                     Playwright smoke test
  .github/workflows/e2e.yml   you write this
```

## Steps

1. `bash setup.sh`; `cd ~/c11-lab05/brewbase`; read `compose.yaml` and the tests.
2. `bash solution.sh` (or write `.github/workflows/e2e.yml` yourself); `bash check.sh`. Expected: static PASS lines, then the API tests, the contract and the `DROP_READINESS` check pass (the script notes whether it used Compose or plain processes).
3. With Docker: `docker compose up -d --build --wait`; `node --test tests/api/`; `node tests/contract_check.js`; open `http://127.0.0.1:8080`, place an order, and see `CONFIRMED`; `docker compose down -v`.
4. `cd e2e && npm install && npx playwright install chromium && npx playwright test`; commit `package-lock.json`.
5. Push to GitHub and run the workflow. Then run it with `drop_readiness` checked and compare the failure with a normal one.
6. Make a Playwright test fail on purpose and download the trace artifact.

## Validation

```bash
bash check.sh
```

Static checks (permissions, `up --wait`, always-run teardown, traces on failure, six services, health checks, no published PostgreSQL port), then the API integration tests and contract check against the running stand-ins and the `DROP_READINESS` check. Playwright and the hosted run are checked by steps 4 to 6.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `docker compose up --wait` times out | An unhealthy service | `docker compose ps`; `docker compose logs orders-api` |
| Port 3000, 5000 or 8080 already in use | Another stack | Stop it or change the published ports |
| `npx playwright test` cannot find a browser | Not installed | `npx playwright install --with-deps chromium` |
| API test times out waiting for `CONFIRMED` | Worker not running or cannot reach the services | `docker compose logs worker` |
| Process mode leaves node or python running (Windows Git Bash) | `kill` signals the shell, not the child | Stop them in Task Manager; on Linux `check.sh` cleans up |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Add a RabbitMQ publish from `orders-api` and make the worker consume it (replace polling).
- Cache the Playwright browsers in the workflow, keyed by the Playwright version.
- Quarantine one test with a tag and a separate non-required job.
