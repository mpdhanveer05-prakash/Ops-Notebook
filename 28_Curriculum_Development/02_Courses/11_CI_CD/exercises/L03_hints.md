# C11-L03 Node.js CI for orders-api: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: adding Node.js 26 only to the unit job</summary>

Change the matrix of the `unit` job to `node: [22, 24, 26]`. The artifact name `junit-node${{ matrix.node }}` stays unique. Compare the wall-clock time of the run (not the sum of job minutes): the legs run in parallel, so the wall time should barely change while the billed minutes grow.
</details>

<details>
<summary>Hint 2: the bug the tests do not cover</summary>

The accepted items are the `ITEMS` set in `orders-api/src/validate.js`. No existing test checks that `mocha` is accepted (it is only used as a valid item inside a list of bad quantities), so removing it leaves CI green. Add `test("accepts mocha", ...)` on the same branch to turn the run red, then restore the item.
</details>

<details>
<summary>Hint 3: reading the cache result</summary>

The lint job prints `npm cache hit - <value>`. Run 1 should print `false` (or an empty value), run 2 `true`. If run 2 is also `false`, compare the cache key lines in the setup-node log: a different runner OS or a changed lock file gives a different key.
</details>

<details>
<summary>Hint 4: the ruleset</summary>

Settings, Rules, Rulesets, New branch ruleset: target the default branch, tick Require a pull request before merging, tick Require status checks to pass, add `ci-success` (it appears in the list only after it has run at least once). Make sure enforcement is Active, not Disabled.
</details>

<details>
<summary>Hint 5: what CI_NOTES.md should say is not verified</summary>

Candidates: behaviour under load, security of dependencies (no audit step yet), the container image (built in C11-L04), deployment, API compatibility with web and inventory-api (contract tests come in C11-L05), and the real RabbitMQ message flow.
</details>
