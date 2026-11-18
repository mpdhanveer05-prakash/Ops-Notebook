# C11-L01 Be the pipeline: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the Makefile fails with "missing separator"</summary>

Recipe lines must start with a tab. Run `cat -A Makefile | head -20`; recipe lines should begin with `^I`. In most editors you can set the file type to "Makefile" so Tab inserts a real tab.
</details>

<details>
<summary>Hint 2: make ci does not stop at the first failure, or lint runs after test</summary>

Check that `.SHELLFLAGS := -euo pipefail -c` is set and that `ci:` lists the targets in the order you want: `ci: deps lint test build package`. make runs prerequisites left to right (unless you pass `-j`, which runs independent ones in parallel).
</details>

<details>
<summary>Hint 3: timings.sh gives zero for every stage</summary>

When `package-lock.json` has not changed, make finds nothing to do for `deps` and finishes instantly; that is correct. If `lint`, `test` and `build` also show 0, the stages are simply under a second and `date +%s` has one-second resolution. Use `date +%s%N` and divide by 1,000,000 for milliseconds, or accept 0 and note that the stage took under a second.
</details>

<details>
<summary>Hint 4: the planted failing test does not fail make ci</summary>

Check which assertion you changed. The test file is `orders-api/test/unit/validate.test.js`; flip the expectation in the first test (`assert.equal(r.ok, false)` where it expected `true`). Then run `npm run test:coverage` alone; it must exit non-zero before you blame the Makefile.
</details>

<details>
<summary>Hint 5: what belongs in PIPELINE_DESIGN.md</summary>

One diagram, one table with a row per job (duration, what it blocks, trigger), one "build once" paragraph (artifact name, a version scheme such as `0.1.0+<short SHA>`, configuration injected at deploy time), one recommendation with two reasons and a risk, and one paragraph on what is not verified (for example: no integration tests against a database yet, no security scan, no deployment).
</details>
