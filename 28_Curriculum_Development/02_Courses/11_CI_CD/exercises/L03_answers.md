# C11-L03 Node.js CI for orders-api: knowledge check answers

1. **b.** `npm ci` installs the version recorded in the lock file (8.13.1) regardless of newer releases. It only fails if the lock file and `package.json` disagree (for example the lock file records a version outside the `^8.13.0` range).

2. **b.** The action caches npm's download cache, with a key that includes a hash of the lock file. It does not cache `node_modules` (a), a pipeline must be correct without it (c), and caches are scoped by branch, so a pull request cannot read another pull request's cache (d).

3. The test command exits non-zero, the `unit` job fails, `ci-success` fails (its `needs` result is `failure`), and the pull request shows a red required check and cannot be merged until coverage rises or the threshold is changed deliberately.

4. With `fail-fast: true`, GitHub cancels the still-running 24 leg as soon as the 22 leg fails, saving minutes but hiding whether 24 would also fail. Prefer `fail-fast: false` when you want the full picture, for example when adding a new Node.js version and you need to know which versions are affected.

5. The test started before PostgreSQL accepted connections; the container was "running" but not "ready". Add health-check options to the service (`--health-cmd "pg_isready -U postgres" --health-interval 5s --health-timeout 5s --health-retries 10`); the runner waits for the container to be healthy before the job's steps run.

6. A required check is identified by its job name. A matrix creates names such as `unit (22)`; renaming the matrix key or adding a version changes the names, so rules point at checks that never report (pull requests blocked forever) or miss new legs (not required, so a failing leg can be merged). A single `ci-success` job that depends on every real job keeps one stable name and fails if any dependency failed or was skipped.

7. ```yaml
   - name: Upload the JUnit report
     if: always()
     uses: actions/upload-artifact@v7
     with:
       name: junit-node${{ matrix.node }}
       path: orders-api/reports/junit.xml
       retention-days: 7
   ```

8. Coverage measures which lines ran, not whether assertions are meaningful; tests can execute code without checking results. Unexercised branches and error paths may hide inside a high line figure (the stand-in shows 96.99 percent lines but 89.86 percent branches). Improvements: add a branch threshold, review coverage of changed lines in pull requests, and add mutation or negative tests for critical logic.

9. A pull request changing only `docs/README.md` does not match the path filter, so the workflow never runs and the required check `ci-success` is never reported; GitHub waits for it. Fixes: remove the `paths` filter from the `pull_request` trigger (run on every pull request; use path logic inside jobs if needed), or add a lightweight workflow without a filter that reports a job with the same name (`ci-success`) when the main workflow is skipped.
