# C11-L05 Test automation strategy in pipelines: reference solution and marking notes

Reference: `labs/LAB05_Integration_And_End_To_End_Tests_In_The_Pipeline/files/` (`compose.yaml`, `e2e.yml`, the three stand-in services, `tests/api/integration.test.js`, `tests/contract_check.js`, `contracts/web-orders.json`, `e2e/`). Verified while authoring: the workflow passes actionlint 1.7.12, `docker compose config` accepts the compose file, and the API tests, the contract verifier and the `DROP_READINESS` 503 behaviour ran green against the stand-ins started as plain processes. **Not run:** the Compose environment, Playwright, and the hosted workflow (no Docker engine, no browser download, no GitHub account).

## Marking

1. **Quantity 21 test:** status 400 and absence of the rejected order by property, not by a count.
2. **Contract:** a third interaction for `GET /orders/{id}`; the learner shows a failing line such as `FAIL contract web->orders-api: ... quantity: expected number, got string` and the revert.
3. **Two failures compared:** the `drop_readiness` run fails in the first step within about a minute, naming the unhealthy service; the test failure comes after the build, environment start and API tests. A developer sees a precise cause in the first case and must read logs or traces in the second.
4. **Trace:** the learner identifies the failing `expect`, the DOM snapshot with the real text and the network call that returned `CONFIRMED`.
5. **Quarantine policy:** tag, owner, expiry date, a non-required job that still runs the quarantined tests; nothing is silently skipped.
6. **Placement:** lint, unit, integration, contract and the smoke test on pull requests; the full E2E suite on `main` and nightly, with a reason (speed against coverage of journeys).

## Common deductions

A fixed `sleep` instead of a condition; assertions on global counts; teardown without `if: always()`; retries without visibility; contracts written by the provider only; E2E tests for every field.
