---
id: C11-L03
course: C11
module: C11-M1
title: Node.js CI for orders-api
level: beginner
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L02]
environment: saas-free
cost: "Free on a public GitHub repository; about 15-25 runner minutes per full run on a private repository (estimate from the syllabus, not measured here)."
tools: ["A free GitHub account (manual part)", "Node.js 22 or newer and npm", "Python 3 with PyYAML", "Git"]
diagrams: []
labs: [C11-LAB03]
deprecations: [DEP-51, DEP-38]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Node.js CI for orders-api

## 1. Lesson introduction

The workflow from C11-L02 proved that GitHub can run something. It did not check anything about Brewbase. This week a pull request to `orders-api` passed review, was merged, and broke production: a validation function accepted a quantity of 0. A unit test would have caught it, but nobody ran the tests; one developer's laptop had Node.js 22 while the server used 24, and another had an old `node_modules` folder that hid a missing dependency.

Continuous integration for a Node.js service is a short list of habits turned into jobs: install exactly what the lock file says, check style, run unit tests with a coverage gate, run integration tests against a real database, try the supported Node.js versions, keep the reports, and make the result a condition of merging. This lesson builds that workflow for `orders-api`, explains each choice (why `npm ci`, why a cache keyed by the lock file, why a gate job), and ends with branch protection so that a red build cannot be merged.

**The problem this lesson solves:** turning "someone should run the tests" into a trustworthy, fast, required check for a Node.js service.

## 2. Prerequisites

- [C11-L02 GitHub Actions fundamentals](L02_GitHub_Actions_Fundamentals.md): events, jobs, outputs, `permissions`.
- C09-L09 and C09-L13: pull requests and protected branches or rulesets (what a required check is for).
- Basic Node.js: `package.json` scripts, `npm install`, the idea of a lock file.

**Self-check:**

1. What does `npm run lint` execute? (The command stored under `scripts.lint` in `package.json`.)
2. What is a lock file for? (It records the exact version of every dependency, including transitive ones.)
3. What does a pull request status check do? (Shows pass or fail from an automated job and, if marked required, blocks the merge.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build a CI workflow for a Node.js service with dependency caching, lint, unit tests and coverage thresholds.
2. Run integration tests against PostgreSQL using service containers.
3. Publish test results as annotations and artifacts, and test across supported Node.js LTS versions with a matrix.
4. Enforce the workflow as a required status check on the protected `main` branch.

## 4. Conceptual explanation

### 4.1 Install exactly what the lock file says

`npm install` may update `package-lock.json` and resolve ranges such as `^8.13.0` to whatever is newest. `npm ci` ("clean install") does the opposite: it deletes `node_modules`, installs exactly the versions recorded in `package-lock.json`, and **fails** if `package.json` and the lock file disagree. In CI always use `npm ci`; the lock file must be committed. This is the first ingredient of reproducible builds (C11-L04 develops the idea). Add `--no-audit --no-fund` to keep logs short; run `npm audit` as its own deliberate step (C11-L26).

### 4.2 `actions/setup-node` and the npm cache

`actions/setup-node` installs a Node.js version on the runner and can cache the **npm download cache** (not `node_modules`) between runs:

```yaml
- uses: actions/setup-node@v7
  with:
    node-version: 24
    cache: npm
    cache-dependency-path: orders-api/package-lock.json
```

The cache key includes a hash of the lock file, so a change to dependencies produces a new key and a fresh download, while an unchanged lock file restores the previous cache. `npm ci` still reinstalls `node_modules`, but from local tarballs instead of the network, which is typically much faster. The action exposes an output `cache-hit` (`true` when an exact match was restored), which the lab prints so you can see the effect on the second run. Remember the L01 rule: the cache may only make the build faster; delete it and the result must be identical.

The `cache-dependency-path` matters in a monorepo: the lock file is in `orders-api/`, not at the repository root, and without the path the action cannot find it. Current `setup-node` also enables caching automatically when `package.json` declares npm in its `packageManager` field; being explicit with `cache: npm` is clearer.

### 4.3 Lint and formatting

Two different tools answer two different questions. **ESLint** analyses code for likely bugs (unused variables, `==` instead of `===`). **Prettier** only checks formatting. Run both as read-only checks (`eslint .` and `prettier --check .`) so that CI never rewrites code; formatting is applied by developers (`prettier --write`) or by an editor hook. They are cheap and fail often, so they belong in the first job of the pipeline.

### 4.4 Unit tests and coverage thresholds

The stand-in `orders-api` uses Node.js's built-in test runner (`node --test`), so no test framework is needed. Jest is the common alternative and works the same way in CI. **Coverage** reports which lines and branches the tests executed. A **threshold** turns the report into a gate:

```text
node --test --experimental-test-coverage --test-coverage-lines=80 ... test/unit/
```

If line coverage falls below 80 percent, the command exits non-zero and the job fails. Two cautions. Coverage measures *execution*, not *assertions*: a test that calls a function and asserts nothing still raises the number. And a threshold should be a floor you ratchet upwards, not a target to game; 80 percent is a conventional starting point that the lab enforces.

### 4.5 JUnit reports, annotations and artifacts

A test log is for humans reading one run. A **JUnit XML report** is a machine-readable file that tools understand. Node's runner writes one with `--test-reporter=junit --test-reporter-destination=reports/junit.xml`, and the lab's `test:ci` script writes both the readable `spec` output to the log and the XML file at the same time.

Two ways to make results visible without opening the log:

- **Annotations:** a log line of the form `::error file=<path>,title=<text>::<message>` makes GitHub attach an error to the pull request. The lab includes a tiny script (`scripts/report-failures.js`) that reads the JUnit file and prints one `::error` line per failed test, plus a Markdown table written to `$GITHUB_STEP_SUMMARY`. You could use a marketplace action for this; writing it yourself shows that annotations are just text.
- **Artifacts:** `actions/upload-artifact` stores files from a job so that humans (and later jobs) can download them. Use the current major (v7 at time of writing; v3 stopped working in January 2025, DEP-51), upload with `if: always()` so a failing run still keeps its report, and give each matrix leg a unique artifact name (v4 and later refuse duplicate names within a run). Set a short `retention-days`; reports rarely need the default.

### 4.6 A matrix over Node.js versions

`strategy.matrix` runs the same job several times with different values:

```yaml
strategy:
  fail-fast: false
  matrix:
    node: [22, 24]
```

Each leg is its own job with `matrix.node` set. Test the LTS lines you actually support. At the time of writing (2026-11-17) Node.js 22, 24 and 26 are all in long-term support; the lab uses 22 and 24 so that a free-plan run stays small, and you would add 26 as you adopt it. `fail-fast: true` (the default) cancels the other legs when one fails, which saves minutes; `false` lets every leg finish so you see *all* the failures, useful when you are checking which versions are affected. `include` adds special combinations and `exclude` removes some. A matrix multiplies cost: three versions on two operating systems is six jobs.

### 4.7 Service containers for integration tests

A unit test uses fakes. An **integration test** uses the real database, because many bugs live in the SQL, the driver and the schema. GitHub Actions can start **service containers** next to a job:

```yaml
services:
  postgres:
    image: postgres:17
    env:
      POSTGRES_PASSWORD: ci-only-password
    ports: ["5432:5432"]
    options: >-
      --health-cmd "pg_isready -U postgres"
      --health-interval 5s --health-timeout 5s --health-retries 10
```

The `options` line passes Docker health-check flags. GitHub waits for the container to become **healthy** before running your steps; without a health check the first test may start before PostgreSQL accepts connections, a classic flaky failure. When the job runs directly on the runner (not in a container), map the port and connect to `localhost:5432`. A message queue follows the same pattern: a `rabbitmq` service with `--health-cmd "rabbitmq-diagnostics -q ping"` and ports 5672. The password here is a throw-away value for a container that lives for minutes inside the runner, so a literal is acceptable; real credentials always come from secrets (C11-L18).

### 4.8 Required checks and the gate job

A check that nobody is forced to respect is advice. In the repository settings you add a branch **ruleset** (or classic branch protection) for `main` that requires a pull request and requires named **status checks** to pass before merging. Branch protection and rulesets on **private** repositories can depend on your GitHub plan; the course uses a public repository so this works on the Free plan (verify the current plan matrix when you use a private one; not checked here).

Three traps, each of which the lab shows you:

1. **The name must match.** A required check is identified by the job name as shown on the pull request. A matrix produces names like `unit (22)` and `unit (24)`; renaming the matrix breaks the rule. The cure is a **gate job** (`ci-success` in the lab) that `needs` all the real jobs, runs with `if: always()`, and fails unless every result is `success`. You require only `ci-success`.
2. **Skipped is not passed everywhere.** A job skipped because a `needs` job failed is "skipped"; the gate job turns that into a failure by examining `needs.*.result`.
3. **Path filters hide the check.** If a workflow does not run at all because `paths` did not match, a *required* check never reports and the pull request waits forever. Either run the workflow on every pull request or add a small always-running workflow that reports the same check name.

### 4.9 Status badges and what a green build promises

A **badge** is an image URL that shows the latest result of a workflow (GitHub offers one under the workflow's menu, **Create status badge**). Put it in the README so everyone sees the state of `main`. A green build promises only what its checks cover: this code installs from the lock file, passes the lint rules, passes these tests at this coverage on these Node.js versions, and talks to PostgreSQL correctly in the tested paths. It does not promise that the tests are good, that the service is secure, that it works under load, or that it can be deployed. Write down what is not covered (C11-L01 assignment) so that "green" is not mistaken for "safe".

## 5. Architecture and working principles

### 5.1 The shape of the workflow

```text
pull request or push to main
  |
  +--> lint (Node 24)        npm ci, eslint, prettier --check
  +--> unit  (Node 22, 24)   npm ci, node --test with 80% line gate, JUnit XML, artifact
  +--> integration (Node 24) PostgreSQL service container, node --test test/integration
  |
  +--> ci-success (always)   fails unless lint, unit, integration all succeeded  <-- the required check
```

The three real jobs have no `needs`, so they run **in parallel**: wall time is the slowest job, not the sum (the L01 critical-path idea). Each job repeats checkout, `setup-node` and `npm ci` because each runs on its own runner; the npm cache is what keeps that repetition cheap. The gate job exists only to give branch protection one stable name.

### 5.2 What the cache does and does not do

```text
run 1:  setup-node: key = npm-<os>-<hash of package-lock.json>  -> miss -> npm ci downloads -> cache saved after the job
run 2:  same lock file -> hit -> npm ci reads tarballs from the restored cache (still reinstalls node_modules)
run 3:  lock file changed -> new key -> miss (setup-node may restore the nearest older cache as a starting point)
```

Caches are written when a job finishes and are visible to later runs on the same branch and the default branch (a pull request can read the base branch's cache but not another pull request's). That is why the second run, not the first, shows the hit, and why a pull request opened right after merging the first workflow may still miss. A cache that is never invalidated (a key that never changes) is a bug source; the lock-file hash prevents it.

### 5.3 Two views of a failure

- In the **log:** the spec reporter prints each test; the failing one shows the assertion message and stack. The `::error` annotation line appears in the log too.
- On the **pull request:** the annotation attaches to the file path, and the **summary** page shows the table written to `$GITHUB_STEP_SUMMARY`. The JUnit artifact lets you download the full machine-readable report.

## 6. Real-world engineering examples

**Example 1: the Node.js 22 regression.** A team runs tests only on the version in production. A dependency update uses an API missing from an older supported line; developers on the older line break on their laptops. A two-leg matrix catches it in the pull request. (Illustrative.)

**Example 2: the flaky first test.** Integration tests fail about one run in ten with `ECONNREFUSED 127.0.0.1:5432`. The workflow had a PostgreSQL service but no health check, so the first test sometimes ran before the database listened. Adding `--health-cmd` removed the flakiness without a single `sleep`.

**Example 3: the check that vanished.** A maintainer renames a matrix key from `node` to `node-version`, and the required checks `unit (22)` and `unit (24)` no longer exist. Pull requests are blocked on checks that will never report. The team adds the `ci-success` gate and requires only it, which survives such renames.

## 7. Technical demonstration

> Environment: the `brewbase` repository from the lab (`orders-api/` stand-in service, workflow `.github/workflows/orders-api-ci.yml`), Node.js 22 or newer. Hosted-run output is described rather than pasted, because it was not produced here.

### 7.1 The commands the jobs run, locally

```bash
cd brewbase/orders-api
npm ci --no-audit --no-fund
npm run lint && npm run format:check
npm run test:ci
```

The last command prints the spec lines and the coverage table (real output of the stand-in on Node.js 26, abridged):

```text
✔ accepts a valid order (2.3ms)
...
ℹ tests 9
ℹ pass 9
ℹ fail 0
ℹ file         | line % | branch % | funcs % | uncovered lines
ℹ  app.js      |  94.62 |    90.48 |  100.00 | 76-77 87-89
ℹ  store.js    | 100.00 |    87.50 |   83.33 |
ℹ  validate.js | 100.00 |   100.00 |  100.00 |
ℹ  version.js  | 100.00 |    50.00 |  100.00 |
ℹ all files    |  96.99 |    89.86 |   93.33 |
```

`reports/junit.xml` now exists. Raise the gate to prove it bites: `node --test --experimental-test-coverage --test-coverage-lines=99 --test-coverage-include='src/**/*.js' test/unit/; echo $?` exits non-zero because 96.99 is below 99.

### 7.2 A planted failure and its annotation

Flip one assertion in `test/unit/validate.test.js` (`assert.equal(r.ok, false)` in the first test), run `npm run test:ci` (exit code 1), then:

```bash
node scripts/report-failures.js reports/junit.xml
```

```text
::error file=test/unit/validate.test.js,title=Test failed: accepts a valid order::Expected values to be strictly equal:
### Unit test results

| Total | Passed | Failed | Skipped |
|---|---|---|---|
| 9 | 8 | 1 | 0 |

- **accepts a valid order**: Expected values to be strictly equal:
```

On GitHub the first line becomes an annotation and the table goes to the step summary. Restore the test.

### 7.3 The workflow, job by job

The full file is `files/orders-api-ci.yml` in the lab. Its key decisions:

```yaml
defaults:
  run:
    shell: bash
    working-directory: orders-api   # the service lives in a subfolder of the monorepo
```

`working-directory` applies to `run:` steps only; `uses:` steps such as `setup-node` need the explicit `cache-dependency-path: orders-api/package-lock.json`. The `unit` job uses the matrix and uploads `junit-node${{ matrix.node }}`. The `integration` job sets `DATABASE_URL` for the whole job, so the same test file that was *skipped* locally (no `DATABASE_URL`) runs against PostgreSQL in CI. The gate:

```yaml
  ci-success:
    if: always()
    needs: [lint, unit, integration]
    steps:
      - env:
          RESULTS: ${{ join(needs.*.result, ' ') }}
        run: |
          for r in $RESULTS; do [ "$r" = "success" ] || exit 1; done
```

### 7.4 Branch protection

In the repository: **Settings, Rules, Rulesets, New branch ruleset**. Target the default branch, enable **Require a pull request before merging** and **Require status checks to pass**, add the check `ci-success`, and enable the option that requires branches to be up to date. Then open a pull request with a failing test: the **Merge** button stays disabled with "Required statuses must pass". The classic route is **Settings, Branches, Add branch protection rule** with the same choices. (Exact labels change over time; the concepts do not.)

## 8. Hands-on lab

**C11-LAB03: Complete CI for orders-api.** Tier `saas-free`. About 120 minutes. Automation `partial`: the scripts install the workflow and run, on your machine, the commands its jobs run, plus static checks of the YAML; the hosted behaviour is manual.

1. `bash setup.sh` creates `~/c11-lab03/brewbase` with `orders-api/` (stand-in service) in a Git repository.
2. Write `.github/workflows/orders-api-ci.yml` (reference: `files/orders-api-ci.yml`).
3. `bash check.sh`: static checks and the local commands, including a planted failing test and a coverage threshold test.
4. Push to a public GitHub repository, open a pull request, and compare the run graph with section 5.1.
5. Push a second commit: find `npm cache hit - true` in the lint job's log.
6. Plant a failing test in a pull request: confirm the annotation, the step summary and the downloadable `junit-node22` artifact.
7. Add the ruleset from 7.4 and confirm that the failing pull request cannot be merged.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `npm ci can only install with an existing package-lock.json` | Lock file not committed, or wrong working directory | Commit it; set `working-directory` |
| `Dependencies lock file is not found` from setup-node | `cache-dependency-path` missing in a monorepo | Point it at `orders-api/package-lock.json` |
| `npm ci` says lock file and package.json are out of sync | `package.json` edited by hand | Run `npm install` locally, commit both files |
| Cache never hits | Lock file changes every run, or the first run just saved it | Compare keys in the log; the second identical run should hit |
| `Error: Conflict: an artifact with this name already exists` | Matrix legs upload the same artifact name | Include `${{ matrix.node }}` in the name |
| Report missing after a failed test | Upload step lacked `if: always()` | Add it |
| `ECONNREFUSED` to PostgreSQL | No health check, or wrong host | Add `--health-cmd`; use `localhost` for a job running on the runner |
| Coverage passes locally, fails in CI | Different Node.js version or different included files | Run the same `test:ci` script on the same version |
| Required check stays "Expected" forever | The check name does not exist or the workflow was filtered out | Require the gate job; run on every pull request |
| Merge allowed with red checks | Ruleset not active, or admin bypass | Check enforcement status and bypass list |

## 10. Best practices

- **`npm ci` in CI,** with the lock file committed and reviewed like code.
- **Cache the download cache keyed by the lock file;** never let the result depend on it.
- **Make every gate fail the job** (lint, tests, coverage threshold), and run the cheap ones first and in parallel with the rest.
- **Test the Node.js versions you support,** no more; keep `fail-fast: false` while diagnosing.
- **Use service containers with health checks** instead of sleeps, and throw-away credentials for them.
- **Keep reports:** JUnit XML as an artifact with a short retention, annotations for the pull request, a summary table.
- **Require one gate job,** not the individual matrix legs, and make sure it always reports.
- **Write down what green does not cover.**

## 11. Knowledge check

Answers are in `exercises/L03_answers.md`.

1. **(Multiple choice)** `package.json` says `"pg": "^8.13.0"` and the lock file pins 8.13.1. Version 8.14.0 is published. What does `npm ci` install?
   a) 8.14.0  b) 8.13.1  c) whichever is newest at the time  d) it fails because a newer version exists

2. **(Multiple choice)** Which statement about the cache from `setup-node` is true?
   a) it caches `node_modules`  b) it caches the npm download cache, keyed by a hash of the lock file  c) it must exist for the build to be correct  d) it is shared between all pull requests

3. **(Predict the output)** Line coverage is 78.4 percent and the script uses `--test-coverage-lines=80`. What happens to the exit code, the job and the pull request?

4. **(Scenario)** A matrix of Node.js 22 and 24 has `fail-fast: true`. The 22 leg fails after 40 seconds; the 24 leg was at 90 seconds. What happens to the 24 leg, and when would you prefer `fail-fast: false`?

5. **(Scenario)** The integration job fails once in ten runs with `ECONNREFUSED` to PostgreSQL. The service container has no `options`. Explain the cause and give the fix, without using `sleep`.

6. **(Conceptual)** Why does the lesson require a `ci-success` job instead of requiring `unit (22)` and `unit (24)` directly? Give two failure modes it avoids.

7. **(Practical)** Write the `upload-artifact` step for a matrix leg so that a failing run still stores `orders-api/reports/junit.xml` for seven days with a name that is unique per Node.js version.

8. **(Conceptual)** A colleague says "coverage is 97 percent, so the tests are good". Give two reasons that is not proven and one improvement to the gate.

9. **(Scenario)** Your workflow has `paths: ["orders-api/**"]`, and `ci-success` is required. A pull request that changes only `docs/README.md` cannot be merged. Why, and what are two ways to fix it?

## 12. Practical assignment

**Scenario.** The `orders-api` team has no automated check. The tech lead asks for CI that is required on `main`, and wants to see it catch a real regression.

**Requirements.** Complete **C11-LAB03** and in addition:

1. Add a third supported Node.js version (26) to the matrix for the unit job only, and record the wall-clock time of the run before and after in `CI_NOTES.md`.
2. Add a `format` step failure demonstration: a pull request with a badly formatted file must fail `lint` while `unit` and `integration` still run (explain in `CI_NOTES.md` why they should).
3. Make a pull request that removes `mocha` from the accepted items in `src/validate.js`, **without** updating tests: show that CI is green (no test accepts a mocha order), then add a test that expects `mocha` to be accepted, show that CI is red, and fix the code. Link the three runs.
4. Show the cache: run twice with no dependency change and record `cache-hit` for both runs; then change a dependency version in `package.json`, regenerate the lock file, and record the third run.
5. Protect `main` with a ruleset that requires `ci-success`, and prove with a screenshot that a red pull request cannot be merged.
6. In `CI_NOTES.md` list three things this CI does not verify.

Acceptance: `bash check.sh` passes; the run links in `CI_NOTES.md` show the three states in item 3; the second run shows a cache hit; the ruleset blocks a failing pull request. Hints: `exercises/L03_hints.md`. Reference solution: `exercises/L03_solution.md`.

## 13. Lesson summary

- `npm ci` installs exactly what the committed lock file says and fails on drift; it is the CI install command.
- `setup-node` with `cache: npm` and a `cache-dependency-path` caches downloads keyed by the lock file; the build must stay correct without it.
- Lint, format check and unit tests with a coverage threshold are cheap gates that run first and in parallel.
- JUnit XML, annotations (`::error ...`), a step summary and `upload-artifact@v7` with `if: always()` make failures visible and keep evidence.
- A matrix tests supported Node.js LTS versions; `fail-fast` trades minutes against information.
- Service containers give integration tests a real PostgreSQL; always add a health check.
- Require one `always()` gate job on the protected branch; beware names that change and workflows skipped by path filters.
- Green means "the checks passed", not "the software is safe".

**Next:** C11-L04 builds a container image from this service in the pipeline and pushes it with immutable identifiers.

## 14. Further learning

All optional.

- **GitHub Actions documentation** (GitHub): building and testing Node.js, service containers, caching, artifacts and required checks. https://docs.github.com/en/actions
- **Continuous Integration** (Martin Fowler): the practices behind a build that stays green. https://martinfowler.com/articles/continuousIntegration.html
