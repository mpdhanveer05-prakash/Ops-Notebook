# C11-LAB03 Complete CI for orders-api

> Lesson: [C11-L03 Node.js CI for orders-api](../../lessons/L03_Node_Js_CI_For_Orders_Api.md) · Tier: `saas-free` · Cost: free on a public repository · About 120 minutes · Status: draft, hosted part not yet run (see lab.yaml)

## Objective

Build the `orders-api` CI workflow: lint, unit tests with an 80 percent coverage gate, integration tests against a PostgreSQL service container, a two-version Node.js LTS matrix and failure annotations. Protect `main` with the check. Success: a pull request with a failing test cannot be merged, a cache hit is visible on the second run, and the test report artifact downloads and opens.

## Environment and cost

Free GitHub account, a public repository (hosted minutes are free there; a private repository would use about 15 to 25 minutes per full run on the Free plan allowance, an estimate). Locally: Node.js 22 or newer, npm, Git, Python 3 with PyYAML.

## Prerequisites

C11-L02 (and its lab) and sections 1 to 7 of C11-L03.

## Tools and versions

`node -v`, `npm -v`. The service is a stand-in (plain Node.js `http`, `pg` for PostgreSQL, ESLint 9, Prettier 3, the built-in test runner). Action versions used: `actions/checkout@v7`, `actions/setup-node@v7`, `actions/upload-artifact@v7` (the current majors on 2026-11-17).

## What you will build

```text
~/c11-lab03/brewbase/
  .github/workflows/orders-api-ci.yml   you write this
  orders-api/                           provided stand-in service
```

## Steps

1. `bash setup.sh`; `cd ~/c11-lab03/brewbase`.
2. Run the service checks by hand once: `cd orders-api && npm ci && npm run lint && npm run test:ci`. Look at `reports/junit.xml`.
3. Write the workflow with the four jobs from the lesson (reference: `files/orders-api-ci.yml`).
4. `bash check.sh`. Expected: PASS lines, `ALL CHECKS PASSED`.
5. Create a public GitHub repository, push, open a pull request. Compare the run graph with lesson section 5.1.
6. Push a second commit and find `npm cache hit - true` in the `lint` job.
7. Create a pull request with a failing test. Confirm: red `unit` legs, an annotation on the file, the summary table, and a downloadable `junit-node22` artifact that opens in a text editor.
8. Add the ruleset from lesson section 7.4 requiring `ci-success`; confirm the failing pull request cannot be merged.

## Validation

```bash
bash check.sh
```

Local checks only: the workflow structure (permissions, matrix, `fail-fast: false`, cache, `npm ci`, PostgreSQL service with health check, `upload-artifact` version, gate job), then `npm ci`, lint and format, the coverage-gated tests, a planted failing test (must fail and must produce an `::error` annotation) and a raised coverage threshold (must fail). Hosted behaviour is proved by steps 5 to 8.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Dependencies lock file is not found` | `cache-dependency-path` missing | Add `orders-api/package-lock.json` |
| Integration job fails with `ECONNREFUSED` | No health check on the service | Add the `options` health flags |
| Merge button still enabled | Ruleset not active, or the check name does not match | Require `ci-success`; check Enforcement is Active |
| `ci-success` missing from the list of checks | It has not run yet | Run the workflow once, then add it |
| Annotation does not appear | `report-failures.js` step skipped | It runs only `if: failure()`; check the unit job really failed |

## Cleanup

```bash
bash cleanup.sh
```

Delete the GitHub repository from its settings if you no longer need it.

## Stretch goals

- Add Node.js 26 to the unit matrix and compare wall time.
- Add a RabbitMQ service container with a health check and a (skipped-by-default) test that connects to it.
- Split lint and tests into separate workflows and explain what happens to the required check.
