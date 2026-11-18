# C11-L01 Be the pipeline: reference solution and marking notes

The reference files are in `labs/LAB01_Be_The_Pipeline_Build_Orders_Api_By_Hand/files/` (`Makefile`, `scripts/timings.sh`). `solution.sh` installs them, runs `make ci`, records `timings.md` and writes `FAILURE_ORDER.md`.

## Marking the lab

- `make ci` exits 0 on a clean tree; non-zero with a planted lint error; non-zero with a planted failing test. (`check.sh` plants both itself and restores them.)
- `timings.md` has rows for deps, lint, test, build, package and a total.
- `FAILURE_ORDER.md` ranks lint first, then unit tests, then build and package, and justifies it with the timings.

## Marking `PIPELINE_DESIGN.md`

A strong answer has:

1. **Diagram:** trigger (pull request and `main`), a parallel pair (lint, unit tests) before one build job, the artifact stored once, integration tests after the build against that artifact, dev, then staging, then production with an approval gate in front of production. Lint or unit tests are marked as the fail-fast point.
2. **Table:** for the stand-in service the measured stages are all a few seconds; the learner must label integration tests, end-to-end and deployment as estimates. Triggers: lint, unit and build on every pull request; package and deploy on `main`; end-to-end nightly or on `main`.
3. **Build once:** the artifact is the `.tgz` (later, a container image identified by digest); the version is semver plus the short commit SHA; configuration (database URL, credentials, feature flags) is supplied per environment, never embedded.
4. **Recommendation:** GitHub Actions for a 12-person team already on GitHub with no restrictions. Reasons: no extra system to run, status checks and permissions are native, and open-source marketplace actions save time. Risk: lock-in to GitHub-specific syntax, and cost if private-repository minutes run out. (Another product is acceptable if the reasons match the scenario.)
5. **Not verified:** for instance behaviour against a real database, performance, security (dependency and image scanning), the deployment itself and rollback.

Partial credit: a design that rebuilds per environment, or puts the slowest tests first without justification, should be sent back with a pointer to sections 4.5 and 4.8.
