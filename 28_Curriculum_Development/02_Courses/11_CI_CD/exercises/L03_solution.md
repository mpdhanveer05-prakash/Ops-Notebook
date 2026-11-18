# C11-L03 Node.js CI for orders-api: reference solution and marking notes

Reference: `labs/LAB03_Complete_CI_For_Orders_Api/files/orders-api-ci.yml` and the stand-in service in `files/orders-api/`. `solution.sh` installs the workflow and runs the lint, format and unit commands locally. `check.sh` was run on Windows (Git Bash, Node.js 26): all static checks, `npm ci`, lint, the coverage-gated tests, a planted failing test, the annotation script and a raised coverage threshold behaved as described. The hosted behaviour (cache hit, matrix legs, service container health, ruleset) was not run.

## Marking

- **Workflow:** parallel `lint`, `unit` (matrix with `fail-fast: false`), `integration` (PostgreSQL service with a health check) and `ci-success` with `if: always()`; `permissions: contents: read`; `npm ci`; `setup-node` with `cache: npm` and `cache-dependency-path`; `upload-artifact@v7` with `if: always()` and a per-version name.
- **Item 1:** the learner shows that wall time barely changes while minutes increase, and mentions the cost on a private repository.
- **Item 2:** `unit` and `integration` still run because failures in one job should not hide failures in others (developers see everything at once). The gate job still fails.
- **Item 3:** green with an untested change, red after the test is added, green after the fix. The learner should say that the first green run proves coverage was missing, not that the change was right.
- **Item 4:** run 1 `false`, run 2 `true`, run 3 (changed lock file) `false`.
- **Item 5:** a screenshot of the disabled Merge button with "Required statuses must pass".
- **Item 6:** at least three credible gaps (see hint 5).

## Common deductions

Requiring individual matrix legs instead of the gate; `npm install` in CI; a cache of `node_modules`; an artifact upload without `if: always()`; a service container without a health check; real credentials in the workflow.
