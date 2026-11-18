---
id: C11-L05
course: C11
module: C11-M2
title: Test automation strategy in pipelines
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L04, C12-L14]
environment: saas-free
cost: "Free on a public GitHub repository; the same Compose environment also runs locally. Playwright downloads a browser build (hundreds of megabytes) on every hosted run unless cached."
tools: ["A free GitHub account (manual part)", "Docker Engine with Compose v2 (for the containerised run)", "Node.js 22 or newer", "Python 3 with PyYAML", "Playwright (installed by the workflow)"]
diagrams: []
labs: [C11-LAB05]
deprecations: [DEP-29]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Test automation strategy in pipelines

## 1. Lesson introduction

The Brewbase CI from the last lessons is green: lint passes, unit tests pass at 97 percent coverage, `orders-api` talks to PostgreSQL. Yet on Thursday customers could place an order and watch it stay `PENDING` forever. Every service worked alone. The `web` page called `orders-api`, the worker called `inventory-api`, and a renamed JSON field in one response broke the hand-off between two components that no test ever put together.

A pipeline does not become trustworthy by adding more of the same tests. It becomes trustworthy by having the **right mix**: many fast tests close to the code, fewer tests that check the joins between components, a very small number that drive the whole system like a user, and rules about what happens when a test is flaky or a signal is weak. This lesson designs that mix for Brewbase, builds the pieces that need a real environment (an ephemeral Docker Compose stack inside the pipeline, a consumer contract, a Playwright smoke test), and sets quality gates that block releases on meaningful signals.

**The problem this lesson solves:** deciding which tests run where in a multi-service pipeline, running them against a realistic and disposable environment, and keeping the results trustworthy.

## 2. Prerequisites

- [C11-L04 Reproducible builds and container images in CI](L04_Reproducible_Builds_And_Container_Images_In_CI.md) and C11-L03: the workflow style, `needs`, artifacts and service containers.
- [C12-L14 Compose for development, CI and multiple environments](../../12_Docker/lessons/L14_Compose_For_Development_CI_And_Multiple_Environments.md): Compose files, health checks, `up --wait`, `down -v`, project names. This lesson uses Compose as a test environment and does not re-teach it.

**Self-check:**

1. What does `docker compose up --wait` do? (Starts services detached and waits until they are running or healthy, failing if they do not become so.)
2. Why use `down -v` at the end of a test run? (It removes containers, networks and volumes so nothing persists into the next run.)
3. What is the difference between a unit test and an integration test? (A unit test checks one unit in isolation with fakes; an integration test checks real components working together.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a test portfolio (unit, integration, contract, end-to-end) for a multi-service system and place each type in the pipeline.
2. Run integration and end-to-end tests against an ephemeral Compose environment inside the pipeline.
3. Detect, quarantine and fix flaky tests without hiding real failures.
4. Define quality gates that block releases on meaningful signals.

## 4. Conceptual explanation

### 4.1 The test pyramid and the test trophy

The **test pyramid** says: write many unit tests, fewer integration tests, and very few end-to-end (UI) tests, because the higher you go the slower, costlier and flakier tests become. The **test trophy** (a popular variation for web and API services) puts the weight on *integration* tests, with a base of static analysis, a thinner layer of unit tests and a small top of end-to-end tests, arguing that tests resembling real use give more confidence per line. They disagree on proportions, not on the principle: **push each check to the cheapest layer that can detect the problem**.

| Layer | What it proves | Typical speed | Where in the pipeline |
|---|---|---|---|
| Static analysis (lint, types) | Code is well-formed, no obvious bugs | seconds | First job, every pull request |
| Unit | One function or class behaves | milliseconds each | Every pull request |
| Integration | A service works with its real database, queue, or another service | seconds each | Every pull request (service containers or Compose) |
| Contract | Two services still agree on the shape of their messages | seconds | Provider pipeline on every change |
| End-to-end (E2E) | The assembled system satisfies a user journey | tens of seconds each | Pull request for a *smoke* subset; full suite on `main` or nightly |

For Brewbase: a quantity-validation bug is a unit-test problem; a SQL error in `PgStore` is an integration problem; the renamed JSON field is a **contract** problem; "customer places an order and sees it confirmed" is an E2E smoke test.

### 4.2 Ephemeral test environments with Compose

For integration and E2E tests you need the real system, but not forever. An **ephemeral environment** is created for one pipeline run and destroyed afterwards. With Compose, the pipeline job is just:

```bash
docker compose up -d --build --wait --wait-timeout 180   # fail the job if anything never becomes healthy
node --test tests/api/                                   # tests talk to localhost ports
docker compose down -v --remove-orphans                  # in a step with if: always()
```

Properties of a good CI environment: every service has a **health check** and dependants use `depends_on` with `condition: service_healthy`, so `--wait` means "ready" (C12-L14); nothing is hard-wired to fixed container names (use the Compose project name, which differs per run when you set `-p`), so parallel runs on one machine do not collide; databases start empty and are seeded by the test run; secrets are throw-away; ports are published only to `127.0.0.1` and only where the test runner needs them; and teardown runs in an `if: always()` step so a failed run still cleans up (on an ephemeral hosted runner the machine vanishes anyway, but on a self-hosted runner leftovers pile up). The lab's `compose.yaml` runs PostgreSQL, RabbitMQ, `orders-api`, `inventory-api`, `worker` and `web`.

A note on versions: Compose v2 is the `docker compose` plugin. The old Python `docker-compose` v1 has had no updates since July 2023 (DEP-29); use `docker compose`.

### 4.3 Contract tests between `web` and `orders-api`

A **contract test** checks the *agreement* between two services without starting both. In **consumer-driven contracts**, the **consumer** (the `web` front end) records what it needs from the provider: "`POST /orders` with an item and quantity returns 201 and a body with numeric `id`, string `item`, numeric `quantity`, string `status`". The **provider** pipeline (`orders-api`) verifies that its real responses still satisfy every consumer's contract. If a developer renames `status` to `state`, the provider build fails *before* release, naming the consumer that would break. Compare this with an E2E test, which would also fail, but later, more slowly, and with a vaguer message.

The lab implements a tiny contract (`contracts/web-orders.json`) and a verifier (`tests/contract_check.js`) so you can read every line. In real projects use an established tool such as **Pact**, which adds versioned contracts, a broker and a "can I deploy" check. The idea, not the tool, is the lesson: contracts are owned by consumers, verified by providers, and run in the provider's CI.

### 4.4 Playwright end-to-end smoke tests

**Playwright** drives a real browser. A **smoke test** is a small set of checks that tell you whether the system is basically alive; ours places one order through the page and waits for `CONFIRMED`. Practices that keep E2E tests useful:

- **Few and valuable:** cover the critical journeys, not every form field.
- **Headless in CI**, with the browser installed by `npx playwright install --with-deps chromium` (a large download; cache it or accept the time).
- **Wait for conditions, never for time:** `expect(locator).toContainText(...)` retries until a timeout. A `sleep(5000)` is both slower and flakier.
- **Stable locators:** test ids or roles, not CSS paths.
- **Traces as artifacts:** `trace: "retain-on-failure"` records a replayable trace (DOM snapshots, network, console) that you upload with `if: failure()`. Opening it turns "it failed in CI" into a time-travel debug session.
- **Retries off at first** (`retries: 0`) so flakiness is visible; add a deliberate retry budget only with the policy in 4.5.

### 4.5 Flaky tests: detect, quarantine, fix

A **flaky** test passes and fails on the same code. It is worse than a failing test: it teaches people to ignore red builds. Handle it as a lifecycle:

1. **Detect:** re-run a failed test on the same commit; if it passes, record it. Track failure rate per test over time (many CI systems and reporters can). A test that fails 2 percent of runs on unchanged code is flaky.
2. **Quarantine:** move it out of the blocking set (a tag, a separate non-required job that still runs and reports) *with an owner and an expiry date*. Quarantine without ownership is deletion by neglect.
3. **Fix the cause:** common causes are time-based waits, shared state or ordering between tests, tests that depend on external services, clock and randomness, and resource races (a test starting before the database is ready, as in L03).
4. **Retire the quarantine** when it is stable, or delete the test if it is not worth keeping.

On **retries**: an automatic retry hides the symptom and costs time; if you use one, keep it small (one retry), make it **visible** (the report shows "passed on retry"), and count retries as a metric to push down. A retry must never turn a genuine, deterministic failure into green; with at most one retry and a log line, a real bug still shows up twice.

### 4.6 Test data and isolation

Tests that share data fail in confusing ways. Make each test **self-contained**: create the data it needs (a new order), assert on *that* data (by the id you just received), and do not depend on tests running in a particular order. Do not assert on global counts that other tests change (`orders.length === 1`). Start each environment from an empty database and a known seed, and reset the environment between runs rather than between tests, because resets are slow. Where a test must change global state (the lab drains the `mocha` stock), make it the only test that touches that item.

### 4.7 Quality gates

A **quality gate** is an automatic decision to block a change. Good gates are *meaningful*, *stable* and *explainable*:

| Gate | Blocks when | Caution |
|---|---|---|
| All required tests pass | any deterministic failure | Flaky tests must be quarantined, not retried forever |
| Coverage threshold | lines below a floor (80 percent in L03) | Execution is not assertion; prefer a floor on *new* code and a ratchet |
| Contract verification | a consumer's agreement is broken | Needs consumer contracts to exist |
| Static analysis | new bugs or vulnerabilities (SonarQube-style analysis is covered in C21) | Tune the rules or people ignore it |
| Pass rate and duration budgets | pass rate on `main` drops, or the pipeline exceeds a time budget | Use as alerts first, gates later |

Too many gates make the pipeline slow and the team hostile; too few make green meaningless. Revisit gates when a defect escaped: which gate should have caught it, and is it missing or ignored?

### 4.8 Test impact: which tests on which change

Running everything on every pull request is slow; running too little misses regressions. **Selective execution** options: path filters (`paths:` so a docs-only change skips the suite, remembering the required-check trap from L03); per-service pipelines in a monorepo (a change under `orders-api/` runs `orders-api` unit and integration tests plus the contracts that involve it); and tooling that maps changed files to affected tests. A safe policy: **narrow on pull requests, complete on `main` and nightly**. If the narrow run misses something, the complete run catches it within hours, and you add the missing mapping.

## 5. Architecture and working principles

### 5.1 Where each test runs

```text
pull request
  ├─ lint, unit (matrix)            seconds     blocks merge
  ├─ integration (service containers)  ~1 min   blocks merge
  ├─ contract verification (provider)  seconds  blocks merge
  └─ e2e smoke (compose + Playwright)  ~3-6 min blocks merge (or runs on main, if too slow)
main
  └─ full e2e suite, image build and push (C11-L04)
nightly
  └─ complete suites, quarantined tests, dependency audits
```

The job in the lab (`brewbase-e2e`) shows the ephemeral environment in one job: start, API tests, contract check, Playwright, traces on failure, logs on failure, teardown always.

### 5.2 Anatomy of the ephemeral job

1. `docker compose up -d --build --wait`: builds the three stand-in images and starts six services; the step fails if a health check never passes, with Compose naming the unhealthy service.
2. `node --test tests/api/`: talks to `127.0.0.1:3000` and `5000`. One test waits for the worker to confirm an order (a real asynchronous path), another drains stock and expects `REJECTED`.
3. `node tests/contract_check.js`: verifies the consumer contract against the running provider.
4. Playwright: opens the page served by nginx, which proxies `/api/` to `orders-api`.
5. On failure: upload traces and report, print the last 200 log lines of every service.
6. Always: `docker compose down -v --remove-orphans`.

### 5.3 The readable failure: `DROP_READINESS`

Brewbase has built-in failure switches. With `DROP_READINESS=true`, `orders-api` reports `/readyz` 503, its health check never passes, and `docker compose up --wait` fails *at the start*, naming the unhealthy container, instead of letting tests fail 3 minutes later with a vague timeout. The lab runs the job in this broken mode to compare the two failure experiences.

## 6. Real-world engineering examples

**Example 1: the field rename.** A back-end developer renames `status` to `state` in a response. Unit tests pass (they test the code that produces it); integration tests pass (they use the new name); the front end breaks in production. A consumer contract would have failed in the provider's pull request with the message "web expects `status`". (Illustrative.)

**Example 2: the suite everyone re-runs.** A team's E2E suite fails randomly about one build in five, and the standing advice is "just re-run". Real regressions get merged because a red build is assumed to be flaky. The team measures per-test failure rates, quarantines the three worst tests with owners, fixes two of them (a fixed sleep, a shared row) and deletes the third. Red means red again.

**Example 3: the browser download tax.** A smoke job spends 90 seconds installing Chromium on every run. The team caches the browser directory keyed by the Playwright version and moves the full suite to `main`, keeping a three-test smoke on pull requests.

## 7. Technical demonstration

> Environment: the lab's `brewbase` folder. The output below was produced by running the stand-ins as plain processes on Windows (Git Bash, Node.js 26, Python 3.13), which is what `check.sh` does when no Docker engine is available. The Compose, Playwright and GitHub parts were not run here.

### 7.1 API integration tests and the contract check

```bash
BASE_URL=http://127.0.0.1:3300 INVENTORY_URL=http://127.0.0.1:5300 node --test tests/api/
BASE_URL=http://127.0.0.1:3300 node tests/contract_check.js
```

```text
✔ services are ready (123.1572ms)
✔ an order is confirmed by the worker and stock goes down (1075.5768ms)
✔ an order for out-of-stock goods is rejected (530.9746ms)
ℹ pass 3
ℹ fail 0
PASS contract web->orders-api: create order
PASS contract web->orders-api: list orders
```

The second test takes about one second because the worker polls every second: a real asynchronous path, which is why the test waits for a condition (`waitFor`) rather than for a fixed time.

### 7.2 Breaking the contract on purpose

Rename `status` to `state` in `orders-api/src/store.js` and the contract verifier prints a line of this form and exits non-zero:

```text
FAIL contract web->orders-api: create order status: expected string, got undefined
```

(In this stand-in the provider's own unit tests would also notice, because they assert on `status`; in a real system the provider's tests are usually updated together with the rename and stay green, which is exactly why the consumer's contract is needed.) Revert the rename.

### 7.3 The compose job

```yaml
      - name: Start the ephemeral environment
        run: docker compose up -d --build --wait --wait-timeout 180
      - name: API integration tests and contract check
        run: |
          node --test tests/api/
          node tests/contract_check.js
      - name: Playwright smoke test
        working-directory: e2e
        run: npx playwright test
      - name: Upload traces and the report on failure
        if: failure()
        uses: actions/upload-artifact@v7
        with:
          name: playwright-traces
          path: |
            e2e/test-results/
            e2e/playwright-report/
      - name: Tear the environment down
        if: always()
        run: docker compose down -v --remove-orphans
```

The whole workflow is `files/e2e.yml` (passes actionlint 1.7.12). The `workflow_dispatch` input `drop_readiness` sets the environment variable that `compose.yaml` passes to `orders-api`.

### 7.4 Reading a Playwright trace

Download the `playwright-traces` artifact, unzip it and run `npx playwright show-trace test-results/<test>/trace.zip` (or drag the zip into the online trace viewer). You see a timeline of actions, a DOM snapshot before and after each, network requests and console messages. Look for the first failing action, then at the network tab: a `503` from `/api/orders` explains a spinner that never finishes.

## 8. Hands-on lab

**C11-LAB05: Integration and end-to-end tests in the pipeline.** Tier `saas-free`. About 120 minutes. Automation `partial`: `check.sh` runs the static checks, the API tests, the contract and the `DROP_READINESS` check (with Compose if Docker works, otherwise with plain processes); the hosted run and Playwright are manual.

1. `bash setup.sh`; read `compose.yaml`, the three stand-ins and the tests.
2. Install the workflow (`solution.sh` or write `.github/workflows/e2e.yml` yourself); `bash check.sh`.
3. With Docker: `docker compose up -d --build --wait`, run the API tests and the contract check from your shell, open `http://127.0.0.1:8080` and place an order.
4. In `e2e/` run `npm install` (commit the lock file it creates), `npx playwright install chromium`, `npx playwright test`.
5. Push to GitHub, run the workflow; then run it with `drop_readiness` true and compare the failure with a normal test failure.
6. Break a test or the contract on purpose and download the trace or read the log.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `docker compose up --wait` fails with an unhealthy service | Health check fails, or `DROP_READINESS=true` | `docker compose ps` and `docker compose logs <service>` |
| Tests fail with connection refused right after start | `--wait` omitted, or no health check | Use `--wait` and real health checks |
| Port already allocated | A previous run was not torn down | `docker compose down -v`; use `if: always()` |
| Playwright cannot launch the browser on the runner | Browser or system libraries missing | `npx playwright install --with-deps chromium` |
| E2E passes locally, fails in CI | Timing, resources, different base URL | Read the trace; wait for conditions; set `WEB_URL` |
| Test passes alone, fails in the full suite | Shared state or order dependence | Isolate data; avoid global assertions |
| "Re-run until green" culture | Flaky tests without a quarantine policy | Measure, quarantine with an owner, fix |
| Contract check passes but the page breaks | The contract is out of date or incomplete | The consumer updates its contract with what it really uses |
| Coverage is high and bugs still escape | Execution is not assertion | Review assertions; add contract and integration tests |

## 10. Best practices

- Push each check to the cheapest layer that can find the problem.
- Use ephemeral environments with health checks, `up --wait`, no fixed names and `down -v` in an `if: always()` step.
- Let consumers write contracts and providers verify them in their own pipeline.
- Keep E2E to a few critical journeys; wait for conditions, use stable locators, keep traces.
- Treat flakiness as a defect with an owner; quarantine visibly and expire quarantines.
- Make tests independent and self-contained; never depend on order.
- Choose gates for meaning and stability; review them after escaped defects.
- Run narrow tests on pull requests and the complete set on `main` and nightly.

## 11. Knowledge check

Answers are in `exercises/L05_answers.md`.

1. **(Multiple choice)** A developer renames a JSON field in `orders-api`; all of its unit and integration tests pass, but the `web` page breaks. Which test type would have caught it earliest and most precisely?
   a) more unit tests  b) a consumer-driven contract test run in the provider pipeline  c) a nightly load test  d) a coverage threshold

2. **(Multiple choice)** What does `docker compose up -d --wait` add compared with `docker compose up -d`?
   a) it publishes all ports  b) it waits until services are running or healthy and fails if they do not become so  c) it deletes old volumes  d) it runs the tests

3. **(Scenario)** An E2E test fails once in ten runs. List the four-step lifecycle you would apply, and say what must accompany a quarantine so it does not become permanent.

4. **(Conceptual)** Why is `sleep 5` before a browser assertion worse than `expect(locator).toContainText(...)` with a timeout? Give two reasons.

5. **(Scenario)** Your Compose job leaves containers running after a failed test on a self-hosted runner, and the next run fails with "port is already allocated". What is wrong with the workflow and what is the fix?

6. **(Predict the output)** `contracts/web-orders.json` says `POST /orders` returns a numeric `id`. The provider is changed so `id` is a string (`"17"`). What does the verifier print and what is its exit code?

7. **(Conceptual)** Place these on the pyramid and say where each runs in the pipeline: a regex helper test; `PgStore` against PostgreSQL; "web and orders-api agree on the order shape"; "customer places an order in a browser".

8. **(Scenario)** The team proposes requiring 95 percent coverage across the repository by next week. Give two risks and a better way to raise coverage over time.

9. **(Practical)** Write the Playwright `use` configuration lines that keep a trace only for failing tests, and the workflow condition that uploads it only when the job failed.

## 12. Practical assignment

**Scenario.** Brewbase wants a pull-request check that proves an order can be placed and confirmed end to end, plus a protection against silent API changes.

**Requirements.** Complete **C11-LAB05** and in addition:

1. Add a third API integration test: an order with `quantity` 21 is rejected with HTTP 400 and does not appear in `GET /orders`.
2. Extend the contract with one more consumer expectation (`GET /orders/{id}` returns `id`, `item`, `quantity` and `status`), then change the provider so it breaks, show the failing contract output, and revert.
3. Run the workflow once normally and once with `drop_readiness` true. In `E2E_NOTES.md` compare the two failures: which step failed, how long the job took, and what a developer sees first.
4. Make a Playwright test fail on purpose (wrong expected text), download the trace artifact and describe in the notes what the trace shows at the failing action.
5. Write a quarantine policy in the notes (tag name, owner, expiry, where quarantined tests still run) and apply it to one test by moving it into a non-required job.
6. State which tests run on pull requests and which on `main` or nightly, with the reason.

Acceptance: `bash check.sh` passes; the normal run passes and tears down the environment (check the always-run step); the `drop_readiness` run fails at the start; the contract failure and the trace are documented; the notes contain the policy and the placement table. Hints: `exercises/L05_hints.md`. Reference solution: `exercises/L05_solution.md`.

## 13. Lesson summary

- Put each check in the cheapest layer that can find the problem: static analysis, unit, integration, contract, then a few end-to-end smoke tests. The pyramid and the trophy differ in proportion, not in principle.
- An ephemeral Compose environment (health checks, `up --wait`, `down -v` in an always-run step) gives integration and E2E tests a real, disposable system.
- Consumer-driven contracts catch breaking API changes in the provider pipeline; use a tool such as Pact in real projects.
- Playwright E2E tests should be few, headless, condition-based and traceable (upload traces on failure).
- Flaky tests are detected, quarantined with an owner and expiry, and fixed; retries are small and visible.
- Make tests independent and self-contained; do not share mutable data.
- Quality gates should be meaningful and stable; review them when defects escape.
- Narrow tests on pull requests, complete tests on `main` and nightly.

**Next:** C11-L06 sets up Nexus Repository Community Edition so dependencies and artifacts have a home that your pipelines control.

## 14. Further learning

All optional.

- **Continuous Integration** (Martin Fowler): self-testing builds and keeping them fast. https://martinfowler.com/articles/continuousIntegration.html
- **GitHub Actions documentation** (GitHub): workflows, artifacts and running containers in jobs. https://docs.github.com/en/actions
