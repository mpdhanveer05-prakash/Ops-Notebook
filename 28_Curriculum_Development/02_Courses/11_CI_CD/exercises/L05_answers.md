# C11-L05 Test automation strategy in pipelines: knowledge check answers

1. **b.** A contract written by the consumer (`web`) and verified in the provider's pipeline fails on the field rename, in the provider's pull request, naming the broken expectation. More unit tests (a) or coverage (d) test the provider against itself; a load test (c) does not check shape.

2. **b.** `--wait` blocks until services are running (or healthy, when they define a health check) and returns a non-zero exit code if they do not, so the job fails at the start with a clear reason.

3. Detect (re-run on the same commit, track the failure rate per test), quarantine (move out of the blocking set but keep running and reporting), fix the cause (waits, shared state, external dependencies, races), and retire the quarantine or delete the test. A quarantine needs an **owner** and an **expiry date**, otherwise it becomes permanent neglect.

4. A fixed sleep is slower when the system is fast (it always waits the full time) and flakier when the system is slow (five seconds may not be enough). A condition-based assertion returns as soon as the condition holds and retries until a timeout, so it is both faster and more tolerant of slow runs.

5. The teardown step is missing or does not run after failures. Add `docker compose down -v --remove-orphans` as a step with `if: always()`; on shared self-hosted runners also give each run a unique project name so runs cannot collide.

6. The verifier prints a line of the form `FAIL contract web->orders-api: create order id: expected number, got string` and exits with code 1 (the verifier exits non-zero when any interaction fails).

7. Regex helper test: unit, every pull request. `PgStore` against PostgreSQL: integration, every pull request (service container or Compose). "web and orders-api agree on the order shape": contract, in the provider pipeline on every change. "Customer places an order in a browser": end-to-end smoke test, on pull requests if fast enough, otherwise on `main`, with the full suite nightly.

8. Risks: people write assertion-free tests to hit the number; the gate blocks unrelated work in low-coverage legacy areas and creates resentment; coverage measures execution rather than behaviour. Better: gate on coverage of **new or changed** code, ratchet the repository floor up a little each time, and review test quality in code review.

9. ```js
   use: { trace: "retain-on-failure" }
   ```
   and in the workflow `if: failure()` on the `actions/upload-artifact` step that uploads `e2e/test-results/` and `e2e/playwright-report/`.
